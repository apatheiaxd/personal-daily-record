package com.hadi.workspace

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException

class TimelineTest {
    private val isi = ByteArray(200_001) { (it * 31 % 251).toByte() }

    @Test
    fun isinyaSampaiUtuh() {
        val o = ByteArrayOutputStream()
        assertEquals(isi.size.toLong(), Timeline.alirkan(ByteArrayInputStream(isi), o, isi.size.toLong()))
        assertArrayEquals(isi, o.toByteArray())
    }

    @Test
    fun yangKebesaranBerhentiSebelumDitulisUtuh() {
        val o = ByteArrayOutputStream()
        try {
            Timeline.alirkan(ByteArrayInputStream(isi), o, 100_000)
            fail("seharusnya ditolak")
        } catch (e: IOException) {
        }
        assertTrue(o.size() <= 100_000)
    }
}
