package com.hadi.workspace

import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.io.File
import java.security.MessageDigest

class AmbilRilisTest {
    private val isi = ByteArray(300_000) { (it * 7 % 251).toByte() }
    private val sidik = MessageDigest.getInstance("SHA-256").digest(isi).joinToString("") { "%02x".format(it) }
    private val rentang = mutableListOf<String?>()
    private lateinit var folder: File
    private lateinit var server: ServerUji
    private lateinit var a: AmbilRilis
    private var kode = 0

    @Before
    fun siap() {
        folder = File.createTempFile("rilis", "").also { it.delete() }
        server = ServerUji { m ->
            val r = m.kepala["range"]
            rentang.add(r)
            if (m.kepala["authorization"] !in setOf("Perangkat rahasia-uji", "Bearer sesi-uji")) {
                Balas(401)
            } else if (kode != 0) {
                Balas(kode, kepala = mapOf("Location" to "/lain"))
            } else if (r == null) {
                Balas(200, isi)
            } else {
                val mulai = r.removePrefix("bytes=").removeSuffix("-").toInt()
                Balas(
                    206, isi.copyOfRange(mulai, isi.size),
                    mapOf("Content-Range" to "bytes $mulai-${isi.size - 1}/${isi.size}")
                )
            }
        }
        a = AmbilRilis(pintu("Perangkat rahasia-uji"))
    }

    @After
    fun beres() {
        server.tutup()
        folder.deleteRecursively()
    }

    private fun pintu(tanda: String) = AmbilRilis.Pintu(server.alamat, tanda)

    private fun gagal(f: () -> Unit) {
        try {
            f()
        } catch (e: Exception) {
            return
        }
        fail("seharusnya gagal")
    }

    @Test
    fun unduhUtuhLaluTidakMengulang() {
        val f = a.unduh("/api/hp/unduh/8.3.2", sidik, isi.size.toLong(), folder)
        assertArrayEquals(isi, f.readBytes())
        a.unduh("/api/hp/unduh/8.3.2", sidik, isi.size.toLong(), folder)
        assertEquals(1, rentang.size)
    }

    @Test
    fun melanjutkanYangPutus() {
        folder.mkdirs()
        File(folder, "$sidik.part").writeBytes(isi.copyOf(100_000))
        val f = a.unduh("/api/hp/unduh/8.3.2", sidik, isi.size.toLong(), folder)
        assertEquals(listOf<String?>("bytes=100000-"), rentang)
        assertArrayEquals(isi, f.readBytes())
    }

    @Test
    fun sesiWebDipakaiKalauTandaPerangkatDicabut() {
        val dicabut = pintu("Perangkat sudah-dicabut")
        val sesi = pintu("Bearer sesi-uji")
        assertEquals(200, AmbilRilis.bergiliran(listOf(dicabut, sesi)) { it.versi() }.first)
        assertEquals(200, AmbilRilis.bergiliran(listOf(sesi)) { it.versi() }.first)
        // Yang sudah terunduh separuh tidak hilang oleh pintu yang ditolak.
        folder.mkdirs()
        File(folder, "$sidik.part").writeBytes(isi.copyOf(100_000))
        rentang.clear()
        val f = AmbilRilis.bergiliran(listOf(dicabut, sesi)) {
            it.unduh("/api/hp/unduh/8.3.2", sidik, isi.size.toLong(), folder)
        }
        assertEquals(listOf<String?>("bytes=100000-", "bytes=100000-"), rentang)
        assertArrayEquals(isi, f.readBytes())
    }

    @Test
    fun semuaDitolakAtauBelumMasuk() {
        for (p in listOf(emptyList(), listOf(pintu("Bearer basi")))) {
            try {
                AmbilRilis.bergiliran(p) { it.versi() }
                fail("seharusnya ditolak")
            } catch (e: AmbilRilis.Ditolak) {
            }
        }
    }

    @Test
    fun berkasTidakCocokDihapus() {
        val lain = "0".repeat(64)
        gagal { a.unduh("/api/hp/unduh/8.3.2", lain, isi.size.toLong(), folder) }
        assertFalse(File(folder, "$lain.apk").exists())
        assertFalse(File(folder, "$lain.part").exists())
    }

    @Test
    fun menolakAlamatAnehDanPengalihan() {
        gagal { a.unduh("/api/hp/unduh/../rahasia", sidik, isi.size.toLong(), folder) }
        gagal { a.unduh("https://lain.test/x", sidik, isi.size.toLong(), folder) }
        assertTrue(rentang.isEmpty())
        kode = 302
        gagal { a.unduh("/api/hp/unduh/8.3.2", sidik, isi.size.toLong(), folder) }
    }
}
