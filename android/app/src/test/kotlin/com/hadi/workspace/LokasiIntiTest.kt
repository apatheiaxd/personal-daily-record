package com.hadi.workspace

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.util.Locale

/** Titik di sini karangan, bukan tempat sungguhan. */
class LokasiIntiTest {
    private lateinit var berkas: File
    private lateinit var antre: AntreTitik
    private lateinit var server: ServerUji
    private val permintaan = mutableListOf<Triple<String, String, String>>()
    private var jawab: (String, String) -> Pair<Int, String> = { _, _ -> 200 to """{"jeda":false,"selang":2}""" }
    private var kepala = mapOf<String, String>()
    private lateinit var k: KirimLokasi

    @Before
    fun siap() {
        berkas = File.createTempFile("antre", ".txt").also { it.delete() }
        antre = AntreTitik(berkas)
        server = ServerUji { m ->
            permintaan.add(Triple(m.cara, m.jalur, m.badan))
            kepala = m.kepala
            val (kode, isi) = jawab(m.cara, m.badan)
            Balas(kode, isi.toByteArray(), if (kode in 300..399) mapOf("Location" to "/lain") else emptyMap())
        }
        k = KirimLokasi(server.alamat + "/", "rahasia-uji")
    }

    @After
    fun beres() {
        server.tutup()
        berkas.delete()
    }

    private fun isi(n: Int) = repeat(n) { antre.tambah(1000L + it, 1.5, 2.5, 10) }

    @Test
    fun barisnyaPersisBentukKontrakDiBahasaApaPun() {
        val lama = Locale.getDefault()
        Locale.setDefault(Locale("id", "ID"))
        try {
            antre.tambah(1700000000, -1.25, 100.5, 12)
            antre.tambah(1700000060, 1.0, 2.0, null)
        } finally {
            Locale.setDefault(lama)
        }
        assertEquals(listOf("[1700000000,-1.250000,100.500000,12]", "[1700000060,1.000000,2.000000,null]"), antre.ambil(9))
    }

    @Test
    fun barisTerpotongDilewatiDanTidakMerusakBerikutnya() {
        isi(1)
        berkas.appendText("[1700,1.2")
        antre.tambah(2000, 1.0, 1.0, 5)
        assertEquals(2, antre.jumlah())
    }

    @Test
    fun antreanPenuhMembuangYangTertua() {
        val kecil = AntreTitik(berkas, 3)
        repeat(20) { kecil.tambah(1700000000L + it, 100.123456, 100.123456, 100) }
        assertTrue(kecil.jumlah() <= 6)
        assertTrue(kecil.ambil(99).last().startsWith("[1700000019,"))
    }

    @Test
    fun kirimDipecahLimaRatusLaluKosong() {
        isi(1100)
        assertTrue(k.habiskan(antre).sah)
        assertEquals(3, permintaan.size)
        assertEquals(0, antre.jumlah())
        assertEquals("Perangkat rahasia-uji", kepala["authorization"])
        assertEquals("1", kepala["x-daily-record"])
        assertTrue(kepala["x-zona"]!!.toInt() in -720..840)
        assertTrue(permintaan[0].third.startsWith("""{"titik":[[1000,1.500000,2.500000,10],["""))
    }

    @Test
    fun tigaBelasEmpatSatuMemecahKiriman() {
        isi(400)
        jawab = { _, b -> if (b.split("],[").size > 100) 413 to "" else 200 to """{"diterima":1,"jeda":false,"selang":5}""" }
        assertEquals(5, k.habiskan(antre).selang)
        assertEquals(0, antre.jumlah())
    }

    @Test
    fun gagalApaPunTidakMembuangTitik() {
        isi(5)
        for (j in listOf(500 to "", 401 to "", 302 to "", 200 to "<html>masuk dulu ke Wi-Fi</html>")) {
            jawab = { _, _ -> j }
            assertFalse(k.habiskan(antre).sah)
            assertEquals(5, antre.jumlah())
        }
        assertFalse(permintaan.any { it.second == "/lain" })
        server.tutup()
        assertEquals(0, k.habiskan(antre).kode)
        assertEquals(5, antre.jumlah())
    }

    @Test
    fun antreanKosongTetapMembacaSetelan() {
        jawab = { _, _ -> 200 to """{ "jeda" : true , "selang" : 15 }""" }
        val j = k.habiskan(antre)
        assertEquals("GET", permintaan.single().first)
        assertEquals(true, j.jeda)
        assertEquals(15, j.selang)
    }

    @Test
    fun setelHanyaMengirimYangDiubah() {
        k.setel(true, null)
        k.setel(null, 5)
        assertEquals(listOf("""{"jeda":true}""", """{"selang":5}"""), permintaan.map { it.third })
        assertTrue(permintaan.all { it.first == "PUT" && it.second == "/api/hp/lokasi/setelan" })
    }

    @Test
    fun diamSesudahSepuluhMenitDanSingkatBilaMasihDiTempatLama() {
        val g = PenentuGerak()
        g.mulai(null)
        assertFalse(g.titik(0, 1.0, 2.0, 10f))
        assertFalse(g.titik(480, 1.0001, 2.0, 10f))
        assertTrue(g.titik(600, 1.0, 2.0001, 10f))
        g.mulai(1.0 to 2.0)
        assertFalse(g.titik(1000, 1.0, 2.0, 10f))
        assertTrue(g.titik(1240, 1.0, 2.0, 10f))
    }

    @Test
    fun bergerakMengulangHitunganDiam() {
        val g = PenentuGerak()
        g.mulai(null)
        // Kira-kira 220 meter tiap dua menit.
        for (i in 0..20) assertFalse(g.titik(i * 120L, 1.0 + i * 0.002, 2.0, 15f))
        assertFalse(g.titik(20 * 120L + 500, 1.04, 2.0, 15f))
        assertTrue(g.titik(20 * 120L + 600, 1.04, 2.0, 15f))
    }
}
