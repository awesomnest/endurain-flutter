package com.endurain.endurain.wear

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.nio.file.Files

class BreadcrumbMathTest {
    private lateinit var tempDir: File
    private lateinit var routeStore: WatchRouteStore

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("watch-routes").toFile()
        routeStore = WatchRouteStore(tempDir)
    }

    @After
    fun tearDown() {
        tempDir.deleteRecursively()
    }

    private val straightRoute =
        WatchRoute(
            id = "route-1",
            name = "Morning Loop",
            points =
                listOf(
                    RoutePoint(0.0, 0.0),
                    RoutePoint(0.0, 0.005), // ~556m east
                    RoutePoint(0.0, 0.010), // ~1112m east
                ),
        )

    @Test
    fun haversineComputesExpectedOneDegreeEquatorialDistance() {
        val dist = BreadcrumbMath.haversineMeters(0.0, 0.0, 0.0, 0.001)
        assertEquals(111.2, dist, 1.0)
    }

    @Test
    fun detectsOnRouteAndRemainingDistanceAccurately() {
        // Midpoint along first segment (0.0, 0.0025): on route, ~834m remaining
        val status = BreadcrumbMath.evaluate(straightRoute, 0.0, 0.0025)
        assertNotNull(status)
        assertFalse(status!!.isOffRoute)
        assertEquals(0.0, status.distanceFromRouteMeters, 0.5)
        assertEquals(834.0, status.remainingDistanceMeters, 5.0)
    }

    @Test
    fun detectsOffRouteBeyond40Meters() {
        // 0.0005 deg north of equator is ~55.6m -> off route (> 40m)
        val off = BreadcrumbMath.evaluate(straightRoute, 0.0005, 0.005)
        assertNotNull(off)
        assertTrue(off!!.isOffRoute)
        assertEquals(55.6, off.distanceFromRouteMeters, 2.0)

        // 0.0002 deg north is ~22.2m -> still on route (<= 40m)
        val on = BreadcrumbMath.evaluate(straightRoute, 0.0002, 0.005)
        assertNotNull(on)
        assertFalse(on!!.isOffRoute)
    }

    @Test
    fun routeStorePersistsListsAndDeletesSyncedRouteJson() {
        val json = """{"id":"r42","name":"River Trail","points":[[38.70,-9.13],[38.71,-9.14],[38.72,-9.15]]}"""
        val saved = routeStore.save("r42", json.toByteArray(Charsets.UTF_8))
        assertNotNull(saved)
        assertEquals("River Trail", saved!!.name)
        assertEquals(3, saved.points.size)

        val loaded = routeStore.get("r42")
        assertEquals(saved, loaded)
        assertEquals(1, routeStore.list().size)

        routeStore.delete("r42")
        assertNull(routeStore.get("r42"))
        assertTrue(routeStore.list().isEmpty())
    }
}
