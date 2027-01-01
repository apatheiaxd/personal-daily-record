package com.hadi.workspace

import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.TimeZone
import kotlin.math.cos
import kotlin.math.hypot

/**
 * Inti rekam lokasi yang tidak bergantung pada Android, supaya bisa diuji di
 * komputer (lihat src/test). Kontraknya: KONTRAK-LOKASI.md.
 *
 * Tak satu pun fungsi di sini menulis koordinat atau token ke log.
 */

fun jarakMeter(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
    val r = Math.PI / 180
    val x = (lon2 - lon1) * r * cos((lat1 + lat2) / 2 * r)
    val y = (lat2 - lat1) * r
    return hypot(x, y) * 6371000.0
}

/**
 * Titik yang belum terkirim, satu baris per titik, bentuknya sudah persis
 * seperti yang dikirim: `[t,lintang,bujur,akurasi]`.
 *
 * Penambahan hanya menempel di ujung, jadi mati mendadak paling banyak
 * merusak baris terakhir; baris yang rusak dilewati saat dibaca.
 */
class AntreTitik(private val berkas: File, private val maks: Int = 60000) {
    private val pola = Regex("""^\[\d+,-?\d+\.\d+,-?\d+\.\d+,(\d+|null)]$""")

    @Synchronized
    fun tambah(t: Long, lat: Double, lon: Double, akurasi: Int?) {
        berkas.parentFile?.mkdirs()
        val baris = String.format(Locale.ROOT, "[%d,%.6f,%.6f,%s]", t, lat, lon, akurasi?.toString() ?: "null")
        // Baris baru di depan ikut menutup baris terakhir yang terpotong.
        berkas.appendText("\n$baris\n")
        // Kira-kira 45 byte per baris; berkas hanya dibaca penuh kalau memang
        // sudah besar. Yang tertua yang dibuang.
        if (berkas.length() > maks * 45L) {
            val semua = baca()
            if (semua.size > maks) tulis(semua.takeLast(maks))
        }
    }

    @Synchronized
    fun jumlah(): Int = baca().size

    @Synchronized
    fun ambil(n: Int): List<String> = baca().take(n)

    @Synchronized
    fun buang(terkirim: List<String>) {
        val set = terkirim.toHashSet()
        tulis(baca().filterNot { it in set })
    }

    @Synchronized
    fun kosongkan() {
        berkas.delete()
    }

    private fun baca(): List<String> =
        if (!berkas.exists()) emptyList() else berkas.readLines().filter { pola.matches(it) }

    private fun tulis(baris: List<String>) {
        if (baris.isEmpty()) {
            berkas.delete()
            return
        }
        val tmp = File(berkas.path + ".tmp")
        tmp.writeText(baris.joinToString("\n", postfix = "\n"))
        if (!tmp.renameTo(berkas)) {
            berkas.delete()
            if (!tmp.renameTo(berkas)) throw java.io.IOException("antrean lokasi tak bisa ditulis")
        }
    }
}

/** Jawaban server. [kode] 0 = tidak tersambung sama sekali. */
class JawabLokasi(val kode: Int, val jeda: Boolean?, val selang: Int?) {
    /** 200 yang benar-benar dari server ini, bukan halaman penyedia Wi-Fi. */
    val sah: Boolean get() = kode == 200 && jeda != null && selang != null
}

class KirimLokasi(private val alamat: String, private val token: String) {
    fun baca(): JawabLokasi = minta("GET", "/api/hp/lokasi", null)

    fun kirim(titik: List<String>): JawabLokasi =
        minta("POST", "/api/hp/lokasi", "{\"titik\":[" + titik.joinToString(",") + "]}")

    fun setel(jeda: Boolean?, selang: Int?): JawabLokasi {
        val isi = listOfNotNull(
            jeda?.let { "\"jeda\":$it" },
            selang?.let { "\"selang\":$it" }
        ).joinToString(",")
        return minta("PUT", "/api/hp/lokasi/setelan", "{$isi}")
    }

    /**
     * Kirim antrean sampai habis. Titik dibuang HANYA sesudah server menjawab
     * 200 dengan bentuk yang dikenal. 413 memecah kiriman jadi separuh.
     */
    fun habiskan(antre: AntreTitik): JawabLokasi {
        var banyak = 500
        var terakhir: JawabLokasi? = null
        while (true) {
            val titik = antre.ambil(banyak)
            if (titik.isEmpty()) return terakhir ?: baca()
            val j = kirim(titik)
            if (j.sah) {
                antre.buang(titik)
                terakhir = j
            } else if (j.kode == 413 && titik.size > 1) {
                banyak = titik.size / 2
            } else {
                return j
            }
        }
    }

    private fun minta(cara: String, jalur: String, badan: String?): JawabLokasi {
        var k: HttpURLConnection? = null
        return try {
            k = URL(alamat.trimEnd('/') + jalur).openConnection() as HttpURLConnection
            k.requestMethod = cara
            k.connectTimeout = 15000
            k.readTimeout = 20000
            // Token tidak boleh ikut ke alamat lain lewat pengalihan.
            k.instanceFollowRedirects = false
            k.useCaches = false
            k.setRequestProperty("Authorization", "Perangkat $token")
            k.setRequestProperty("X-Daily-Record", "1")
            k.setRequestProperty(
                "X-Zona", (TimeZone.getDefault().getOffset(System.currentTimeMillis()) / 60000).toString()
            )
            k.setRequestProperty("Accept", "application/json")
            if (badan != null) {
                val b = badan.toByteArray(Charsets.UTF_8)
                k.doOutput = true
                k.setFixedLengthStreamingMode(b.size)
                k.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                k.outputStream.use { it.write(b) }
            }
            val kode = k.responseCode
            val teks = if (kode == 200) k.inputStream.bufferedReader().use { it.readText() } else ""
            JawabLokasi(
                kode,
                Regex("\"jeda\"\\s*:\\s*(true|false)").find(teks)?.groupValues?.get(1)?.toBoolean(),
                Regex("\"selang\"\\s*:\\s*(\\d{1,3})").find(teks)?.groupValues?.get(1)?.toInt()
            )
        } catch (e: Exception) {
            JawabLokasi(0, null, null)
        } finally {
            k?.disconnect()
        }
    }
}

/**
 * Memutuskan kapan HP dianggap diam, supaya pencarian lokasi bisa berhenti.
 *
 * Diam = tetap di sekitar satu jangkar selama sepuluh menit. Batas
 * singgah dihitung server dan boleh lebih pendek: sebelum dianggap diam,
 * titiknya tetap direkam tiap selang. Terbangun lalu ternyata masih di tempat yang sama cukup empat
 * menit: berjalan ke dapur tak perlu dibayar sepuluh menit GPS.
 */
class PenentuGerak(
    private val radius: Double = 80.0,
    private val diamDetik: Long = 600,
    private val diamSingkat: Long = 240
) {
    private var asal: Pair<Double, Double>? = null
    private var jangkar: Pair<Double, Double>? = null
    private var sejak = 0L
    private var batas = diamDetik

    fun mulai(dari: Pair<Double, Double>?) {
        asal = dari
        jangkar = null
        batas = diamDetik
    }

    /** true = sudah cukup lama di tempat yang sama. */
    fun titik(t: Long, lat: Double, lon: Double, akurasi: Float): Boolean {
        val j = jangkar
        if (j == null) {
            val a = asal
            batas = if (a != null && jarakMeter(a.first, a.second, lat, lon) <= 100) diamSingkat else diamDetik
            jangkar = lat to lon
            sejak = t
            return false
        }
        if (jarakMeter(j.first, j.second, lat, lon) > radius + akurasi / 2) {
            jangkar = lat to lon
            sejak = t
            batas = diamDetik
            return false
        }
        return t - sejak >= batas
    }
}
