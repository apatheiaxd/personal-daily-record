package com.hadi.workspace

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Mengambil satu rilis dari server tempat HP ini masuk.
 *
 * Bagian ini tidak bergantung pada Android, jadi diuji di komputer.
 */
class AmbilRilis(private val pintu: Pintu) {
    /** [tanda] = isi kepala Authorization: tanda perangkat atau sesi web. */
    class Pintu(val alamat: String, val tanda: String)

    /** Server tidak mengenali tandanya (401). */
    class Ditolak : IOException("kode 401")

    companion object {
        /**
         * Coba [pintu] satu per satu sampai ada yang diterima. Tanda perangkat
         * bisa sudah dicabut sementara sesi webnya masih berlaku, atau
         * sebaliknya. Galat selain penolakan tidak disembunyikan.
         */
        fun <T> bergiliran(pintu: List<Pintu>, f: (AmbilRilis) -> T): T {
            for (p in pintu) {
                try {
                    return f(AmbilRilis(p))
                } catch (e: Ditolak) {
                }
            }
            throw Ditolak()
        }
    }

    @Volatile
    var terunduh = 0L
        private set

    private fun buka(jalur: String): HttpURLConnection =
        (URL(pintu.alamat.trimEnd('/') + jalur).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15000
            readTimeout = 30000
            // Token tidak boleh ikut ke alamat lain lewat pengalihan.
            instanceFollowRedirects = false
            useCaches = false
            setRequestProperty("Authorization", pintu.tanda)
        }

    /** Kode dan badan jawabannya apa adanya; dibaca di sisi Dart. */
    fun versi(): Pair<Int, String> {
        val k = buka("/api/hp/versi")
        try {
            val kode = k.responseCode
            if (kode == 401) throw Ditolak()
            return kode to if (kode == 200) k.inputStream.bufferedReader().use { it.readText() } else ""
        } finally {
            k.disconnect()
        }
    }

    /**
     * Unduh ke [folder], melanjutkan yang putus, lalu cocokkan sha256. Berkas
     * hanya dikembalikan kalau cocok; kalau tidak, ia dihapus.
     */
    fun unduh(jalur: String, sha256: String, ukuran: Long, folder: File): File {
        require(Regex("^/api/hp/unduh/[0-9]+\\.[0-9]+\\.[0-9]+$").matches(jalur)) { "alamat unduhan aneh" }
        require(Regex("^[0-9a-f]{64}$").matches(sha256)) { "sidik jari berkas aneh" }
        require(ukuran in 1..400_000_000L) { "ukuran berkas aneh" }
        folder.mkdirs()
        val jadi = File(folder, "$sha256.apk")
        val paruh = File(folder, "$sha256.part")
        folder.listFiles()?.forEach { if (it != jadi && it != paruh) it.delete() }
        terunduh = 0
        if (jadi.exists()) {
            if (sidik(jadi) == sha256) return jadi
            jadi.delete()
        }

        if (paruh.length() > ukuran) paruh.delete()
        if (paruh.length() < ukuran) {
            val mulai = paruh.length()
            val k = buka(jalur)
            try {
                if (mulai > 0) k.setRequestProperty("Range", "bytes=$mulai-")
                val kode = k.responseCode
                if (kode == 401) throw Ditolak()
                val sambung = mulai > 0 && kode == 206 &&
                    k.getHeaderField("Content-Range")?.startsWith("bytes $mulai-") == true
                if (kode != 200 && !sambung) {
                    paruh.delete()
                    throw IOException("kode $kode")
                }
                terunduh = if (sambung) mulai else 0
                k.inputStream.use { masuk ->
                    FileOutputStream(paruh, sambung).use { keluar ->
                        val b = ByteArray(64 * 1024)
                        while (true) {
                            val n = masuk.read(b)
                            if (n < 0) break
                            keluar.write(b, 0, n)
                            terunduh += n
                            if (terunduh > ukuran) throw IOException("lebih besar dari yang dijanjikan")
                        }
                    }
                }
            } finally {
                k.disconnect()
            }
        }
        if (paruh.length() < ukuran) throw IOException("unduhan terputus")
        if (sidik(paruh) != sha256) {
            paruh.delete()
            throw IOException("berkasnya tidak cocok")
        }
        if (!paruh.renameTo(jadi)) throw IOException("tidak bisa disimpan")
        return jadi
    }

    private fun sidik(f: File): String {
        val m = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { s ->
            val b = ByteArray(64 * 1024)
            while (true) {
                val n = s.read(b)
                if (n < 0) break
                m.update(b, 0, n)
            }
        }
        return m.digest().joinToString("") { "%02x".format(it) }
    }
}

object Pembaru {
    @Volatile
    private var jalan: AmbilRilis? = null

    fun terunduh(): Long = jalan?.terunduh ?: 0

    /** versionCode asli yang terpasang (arm64 = 2000 + nomor bangun). */
    fun kodeTerpasang(c: Context): Long =
        PackageInfoCompat.getLongVersionCode(c.packageManager.getPackageInfo(c.packageName, 0))

    /** Yang dimiliki HP ini: tanda perangkat dari Rekam lokasi, lalu sesi web. */
    private fun pintu(c: Context): List<AmbilRilis.Pintu> {
        val semua = mutableListOf<AmbilRilis.Pintu>()
        val token = LokasiSimpan.token(c)
        val alamat = LokasiSimpan.alamat(c)
        if (token != null && alamat.isNotEmpty()) semua += AmbilRilis.Pintu(alamat, "Perangkat $token")
        try {
            Brankas.baca(c, "sesi")?.let {
                val j = JSONObject(it)
                val a = j.optString("alamat")
                val s = j.optString("sesi")
                if (a.isNotEmpty() && s.isNotEmpty()) semua += AmbilRilis.Pintu(a, "Bearer $s")
            }
        } catch (e: Exception) {
        }
        return semua
    }

    fun cek(c: Context): Map<String, Any> {
        val (kode, badan) = try {
            AmbilRilis.bergiliran(pintu(c)) { it.versi() }
        } catch (e: AmbilRilis.Ditolak) {
            401 to ""
        }
        return mapOf("kode" to kode, "badan" to badan, "terpasang" to kodeTerpasang(c))
    }

    fun unduh(c: Context, jalur: String, sha256: String, ukuran: Long): String {
        try {
            val f = AmbilRilis.bergiliran(pintu(c)) {
                jalan = it
                it.unduh(jalur, sha256, ukuran, File(c.cacheDir, "pembaruan"))
            }
            val info = c.packageManager.getPackageArchiveInfo(f.path, 0)
            if (info == null || info.packageName != c.packageName ||
                PackageInfoCompat.getLongVersionCode(info) <= kodeTerpasang(c)
            ) {
                f.delete()
                throw IOException("bukan pembaruan aplikasi ini")
            }
            return f.path
        } finally {
            jalan = null
        }
    }

    /**
     * Tulis cadangan ke folder Download umum, yang tidak ikut terhapus saat
     * aplikasinya dicopot. false = Android lama yang butuh pemilih berkas.
     */
    fun cadangkan(c: Context, nama: String, isi: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val r = c.contentResolver
        val uri = r.insert(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, nama)
                put(MediaStore.Downloads.MIME_TYPE, "application/json")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Personal Daily Record")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
        ) ?: throw IOException("folder Download tidak bisa ditulis")
        try {
            (r.openOutputStream(uri) ?: throw IOException("folder Download tidak bisa ditulis"))
                .use { it.write(isi.toByteArray(Charsets.UTF_8)) }
            r.update(uri, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null)
            return true
        } catch (e: Exception) {
            r.delete(uri, null, null)
            throw e
        }
    }

    /** false = pemiliknya belum mengizinkan; layar izinnya sudah dibuka. */
    fun pasang(a: MainActivity, jalur: String): Boolean {
        val f = File(jalur)
        if (f.parentFile != File(a.cacheDir, "pembaruan") || !f.exists()) throw IOException("berkasnya tidak ada")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !a.packageManager.canRequestPackageInstalls()) {
            a.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${a.packageName}"))
            )
            return false
        }
        a.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(
                    FileProvider.getUriForFile(a, "${a.packageName}.berkas", f),
                    "application/vnd.android.package-archive"
                )
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        return true
    }
}
