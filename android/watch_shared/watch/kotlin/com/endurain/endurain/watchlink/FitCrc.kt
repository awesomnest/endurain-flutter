package com.endurain.endurain.watchlink

/**
 * Standard Garmin FIT CRC-16 checksum (nibble lookup table from the FIT SDK).
 *
 * Used for both the 14-byte FIT file header (bytes 0..11) and the trailing
 * 2-byte file integrity CRC.
 */
object FitCrc {
    private val CRC_TABLE =
        intArrayOf(
            0x0000, 0xCC01, 0xD801, 0x1400,
            0xF001, 0x3C00, 0x2800, 0xE401,
            0xA001, 0x6C00, 0x7800, 0xB401,
            0x5000, 0x9C01, 0x8801, 0x4400,
        )

    fun update(
        crc: Int,
        byte: Byte,
    ): Int {
        val value = byte.toInt() and 0xFF
        var current = crc and 0xFFFF

        // Low nibble
        var tmp = CRC_TABLE[current and 0x0F]
        current = (current ushr 4) and 0x0FFF
        current = current xor tmp xor CRC_TABLE[value and 0x0F]

        // High nibble
        tmp = CRC_TABLE[current and 0x0F]
        current = (current ushr 4) and 0x0FFF
        current = current xor tmp xor CRC_TABLE[(value ushr 4) and 0x0F]

        return current and 0xFFFF
    }

    fun compute(
        bytes: ByteArray,
        offset: Int = 0,
        length: Int = bytes.size - offset,
    ): Int {
        var crc = 0
        for (i in offset until (offset + length)) {
            crc = update(crc, bytes[i])
        }
        return crc and 0xFFFF
    }
}
