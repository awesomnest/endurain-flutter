package com.endurain.endurain.wear

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.ParcelUuid
import android.util.Log
import androidx.core.content.ContextCompat
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.util.concurrent.ConcurrentHashMap

/**
 * Connects directly to external BLE Heart Rate, Cycling Speed/Cadence, and
 * Cycling Power sensors from the Wear OS watch without needing the phone.
 */
class BleSensorManager(
    context: Context,
    private val preferences: BleSensorPreferences = BleSensorPreferences(context),
) : BleSensorSource {
    private val appContext = context.applicationContext
    private val adapter: BluetoothAdapter? by lazy {
        appContext.getSystemService(BluetoothManager::class.java)?.adapter
    }

    private val mutableState = MutableStateFlow(BleSensorUiState(saved = preferences.load()))
    override val state: StateFlow<BleSensorUiState> = mutableState.asStateFlow()

    private val activeGatts = ConcurrentHashMap<String, BluetoothGatt>()
    private val lastCrankByAddress = ConcurrentHashMap<String, CscCrankSample>()
    private var scanCallback: ScanCallback? = null

    fun hasScanPermission(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

    fun hasConnectPermission(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

    @SuppressLint("MissingPermission")
    fun startScan() {
        val scanner = adapter?.bluetoothLeScanner
        if (scanner == null || !hasScanPermission()) return
        stopScan()
        val filters =
            listOf(
                BleSensorParser.HEART_RATE_SERVICE_UUID,
                BleSensorParser.CSC_SERVICE_UUID,
                BleSensorParser.CYCLING_POWER_SERVICE_UUID,
            ).map { ScanFilter.Builder().setServiceUuid(ParcelUuid(it)).build() }
        val settings =
            ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                .build()
        val callback =
            object : ScanCallback() {
                override fun onScanResult(callbackType: Int, result: ScanResult) {
                    handleScanResult(result)
                }

                override fun onScanFailed(errorCode: Int) {
                    Log.w(TAG, "BLE scan failed with code $errorCode")
                    mutableState.update { it.copy(scanning = false) }
                }
            }
        scanCallback = callback
        mutableState.update { it.copy(scanning = true, discovered = emptyList()) }
        runCatching { scanner.startScan(filters, settings, callback) }
            .onFailure { error ->
                Log.w(TAG, "Could not start BLE scan", error)
                scanCallback = null
                mutableState.update { it.copy(scanning = false) }
            }
    }

    @SuppressLint("MissingPermission")
    fun stopScan() {
        val callback = scanCallback ?: return
        scanCallback = null
        if (hasScanPermission()) {
            runCatching { adapter?.bluetoothLeScanner?.stopScan(callback) }
        }
        mutableState.update { it.copy(scanning = false) }
    }

    fun saveSensor(sensor: SavedBleSensor) {
        val updated = preferences.save(sensor)
        mutableState.update { it.copy(saved = updated) }
    }

    @SuppressLint("MissingPermission")
    fun removeSensor(address: String) {
        val updated = preferences.remove(address)
        disconnect(address)
        mutableState.update { it.copy(saved = updated) }
    }

    @SuppressLint("MissingPermission")
    override fun connectSaved() {
        val btAdapter = adapter
        if (btAdapter == null || !btAdapter.isEnabled || !hasConnectPermission()) return
        for (sensor in mutableState.value.saved) {
            if (activeGatts.containsKey(sensor.address)) continue
            runCatching {
                val device = btAdapter.getRemoteDevice(sensor.address)
                val gatt = device.connectGatt(appContext, true, gattCallback(sensor), BluetoothDevice.TRANSPORT_LE)
                if (gatt != null) activeGatts[sensor.address] = gatt
            }.onFailure { error ->
                Log.w(TAG, "Could not connect to BLE sensor ${sensor.address}", error)
            }
        }
    }

    @SuppressLint("MissingPermission")
    override fun disconnectAll() {
        stopScan()
        val addresses = activeGatts.keys.toList()
        addresses.forEach(::disconnect)
        lastCrankByAddress.clear()
        mutableState.update {
            it.copy(
                connectedAddresses = emptySet(),
                reading = BleSensorReading(),
            )
        }
    }

    @SuppressLint("MissingPermission")
    private fun disconnect(address: String) {
        val gatt = activeGatts.remove(address)
        lastCrankByAddress.remove(address)
        if (gatt != null && hasConnectPermission()) {
            runCatching {
                gatt.disconnect()
                gatt.close()
            }
        }
        mutableState.update { it.copy(connectedAddresses = it.connectedAddresses - address) }
    }

    @SuppressLint("MissingPermission")
    private fun handleScanResult(result: ScanResult) {
        val address = result.device?.address ?: return
        val uuids = result.scanRecord?.serviceUuids.orEmpty().map { it.uuid }.toSet()
        val type =
            when {
                BleSensorParser.HEART_RATE_SERVICE_UUID in uuids -> BleSensorType.HEART_RATE
                BleSensorParser.CYCLING_POWER_SERVICE_UUID in uuids -> BleSensorType.POWER
                BleSensorParser.CSC_SERVICE_UUID in uuids -> BleSensorType.CADENCE
                else -> return
            }
        val name =
            result.scanRecord?.deviceName?.takeIf { it.isNotBlank() }
                ?: (if (hasConnectPermission()) result.device.name else null)?.takeIf { it.isNotBlank() }
                ?: address
        val candidate = SavedBleSensor(address = address, name = name, type = type)
        mutableState.update { current ->
            if (current.discovered.any { it.address == address }) {
                current
            } else {
                current.copy(discovered = current.discovered + candidate)
            }
        }
    }

    private fun gattCallback(sensor: SavedBleSensor): BluetoothGattCallback =
        object : BluetoothGattCallback() {
            @SuppressLint("MissingPermission")
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    mutableState.update { it.copy(connectedAddresses = it.connectedAddresses + sensor.address) }
                    if (hasConnectPermission()) runCatching { gatt.discoverServices() }
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    lastCrankByAddress.remove(sensor.address)
                    mutableState.update {
                        val updatedConnected = it.connectedAddresses - sensor.address
                        val updatedReading =
                            if (sensor.type == BleSensorType.HEART_RATE) {
                                it.reading.copy(heartRateBpm = null, heartRateAtMillis = null)
                            } else {
                                it.reading
                            }
                        it.copy(connectedAddresses = updatedConnected, reading = updatedReading)
                    }
                }
            }

            @SuppressLint("MissingPermission")
            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                if (status != BluetoothGatt.GATT_SUCCESS || !hasConnectPermission()) return
                val targets =
                    listOf(
                        BleSensorParser.HEART_RATE_SERVICE_UUID to BleSensorParser.HEART_RATE_MEASUREMENT_UUID,
                        BleSensorParser.CSC_SERVICE_UUID to BleSensorParser.CSC_MEASUREMENT_UUID,
                        BleSensorParser.CYCLING_POWER_SERVICE_UUID to BleSensorParser.CYCLING_POWER_MEASUREMENT_UUID,
                    )
                for ((serviceUuid, charUuid) in targets) {
                    val characteristic = gatt.getService(serviceUuid)?.getCharacteristic(charUuid) ?: continue
                    enableNotifications(gatt, characteristic)
                }
            }

            override fun onCharacteristicChanged(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                value: ByteArray,
            ) {
                handleCharacteristicValue(sensor.address, characteristic.uuid, value)
            }

            @Deprecated("Deprecated on API 33+")
            override fun onCharacteristicChanged(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
            ) {
                @Suppress("DEPRECATION")
                val value = characteristic.value ?: return
                handleCharacteristicValue(sensor.address, characteristic.uuid, value)
            }
        }

    @SuppressLint("MissingPermission")
    private fun enableNotifications(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
    ) {
        gatt.setCharacteristicNotification(characteristic, true)
        val descriptor = characteristic.getDescriptor(BleSensorParser.CLIENT_CHARACTERISTIC_CONFIG_UUID) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            gatt.writeDescriptor(descriptor, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
        } else {
            @Suppress("DEPRECATION")
            descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
            @Suppress("DEPRECATION")
            gatt.writeDescriptor(descriptor)
        }
    }

    private fun handleCharacteristicValue(
        address: String,
        uuid: java.util.UUID,
        bytes: ByteArray,
    ) {
        val now = System.currentTimeMillis()
        when (uuid) {
            BleSensorParser.HEART_RATE_MEASUREMENT_UUID -> {
                val bpm = BleSensorParser.parseHeartRate(bytes) ?: return
                mutableState.update {
                    it.copy(reading = it.reading.copy(heartRateBpm = bpm, heartRateAtMillis = now))
                }
            }
            BleSensorParser.CSC_MEASUREMENT_UUID -> {
                val sample = BleSensorParser.parseCscCrankSample(bytes) ?: return
                val previous = lastCrankByAddress.put(address, sample) ?: return
                val rpm = BleSensorParser.computeCadenceRpm(previous, sample) ?: return
                mutableState.update {
                    it.copy(reading = it.reading.copy(cadenceRpm = rpm, cadenceAtMillis = now))
                }
            }
            BleSensorParser.CYCLING_POWER_MEASUREMENT_UUID -> {
                val parsed = BleSensorParser.parseCyclingPower(bytes) ?: return
                var cadence: Int? = null
                parsed.crankSample?.let { crank ->
                    val previous = lastCrankByAddress.put(address, crank)
                    if (previous != null) {
                        cadence = BleSensorParser.computeCadenceRpm(previous, crank)
                    }
                }
                mutableState.update {
                    it.copy(
                        reading =
                            it.reading.copy(
                                powerWatts = parsed.instantaneousPowerWatts,
                                powerAtMillis = now,
                                cadenceRpm = cadence ?: it.reading.cadenceRpm,
                                cadenceAtMillis = if (cadence != null) now else it.reading.cadenceAtMillis,
                            ),
                    )
                }
            }
        }
    }
}
