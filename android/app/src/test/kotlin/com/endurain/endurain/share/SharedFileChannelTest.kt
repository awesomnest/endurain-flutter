package com.endurain.endurain.share

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SharedFileChannelTest {
    @Test
    fun resolvesSupportedExtensionFromFilename() {
        assertEquals(
            ".fit",
            SharedFileChannel.resolveSupportedExtension("wahoo_ride.FIT", "application/octet-stream", ByteArray(0), 0),
        )
        assertEquals(
            ".gpx",
            SharedFileChannel.resolveSupportedExtension("morning.gpx", "*/*", ByteArray(0), 0),
        )
        assertEquals(
            ".tcx",
            SharedFileChannel.resolveSupportedExtension("session.tcx", "text/xml", ByteArray(0), 0),
        )
    }

    @Test
    fun resolvesSupportedExtensionFromMimeAndHeaderMagicBytes() {
        assertEquals(
            ".gpx",
            SharedFileChannel.resolveSupportedExtension("export", "application/gpx+xml", ByteArray(0), 0),
        )
        assertEquals(
            ".tcx",
            SharedFileChannel.resolveSupportedExtension("export", "application/vnd.garmin.tcx+xml", ByteArray(0), 0),
        )

        val fitHeader = byteArrayOf(
            0x0E, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            '.'.code.toByte(), 'F'.code.toByte(), 'I'.code.toByte(), 'T'.code.toByte(),
        )
        assertEquals(
            ".fit",
            SharedFileChannel.resolveSupportedExtension("12345", "application/octet-stream", fitHeader, fitHeader.size),
        )

        val gpxSnippet = "<?xml version=\"1.0\"?><gpx version=\"1.1\"></gpx>".toByteArray()
        assertEquals(
            ".gpx",
            SharedFileChannel.resolveSupportedExtension(null, "text/xml", gpxSnippet, gpxSnippet.size),
        )

        val tcxSnippet = "<TrainingCenterDatabase xmlns=\"http://www.garmin.com\"/>".toByteArray()
        assertEquals(
            ".tcx",
            SharedFileChannel.resolveSupportedExtension(null, "*/*", tcxSnippet, tcxSnippet.size),
        )
    }

    @Test
    fun rejectsUnsupportedNonWorkoutFiles() {
        val pngHeader = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        assertNull(
            SharedFileChannel.resolveSupportedExtension("photo.png", "image/png", pngHeader, pngHeader.size),
        )
        assertNull(
            SharedFileChannel.resolveSupportedExtension("notes.txt", "text/plain", "hello".toByteArray(), 5),
        )
    }
}
