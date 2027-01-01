package com.hadi.workspace

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * Menyeberangkan Timeline.json antara pemilih berkas Android dan folder
 * sementara aplikasi. Isinya riwayat lokasi: sisi Dart menghapusnya begitu
 * selesai dipakai.
 */
object Timeline {
    /** Sama dengan batas server. */
    const val MAKS = 200L * 1024 * 1024

    fun folder(c: Context) = File(c.cacheDir, "timeline")

    fun ambil(c: Context, uri: Uri): String {
        val f = File(folder(c).apply { mkdirs() }, "masuk.json")
        try {
            (c.contentResolver.openInputStream(uri) ?: throw IOException("Berkasnya tidak terbaca."))
                .use { masuk -> f.outputStream().use { alirkan(masuk, it, MAKS) } }
        } catch (e: Exception) {
            f.delete()
            throw e
        }
        return f.path
    }

    fun simpan(c: Context, f: File, uri: Uri): Boolean {
        try {
            (c.contentResolver.openOutputStream(uri, "wt") ?: throw IOException("Berkasnya tidak bisa ditulis."))
                .use { keluar -> f.inputStream().use { alirkan(it, keluar, Long.MAX_VALUE) } }
        } catch (e: Exception) {
            // Cadangan yang terpotong lebih berbahaya daripada tidak ada.
            try {
                DocumentsContract.deleteDocument(c.contentResolver, uri)
            } catch (_: Exception) {
            }
            throw e
        }
        return true
    }

    fun alirkan(masuk: InputStream, keluar: OutputStream, maks: Long): Long {
        val b = ByteArray(64 * 1024)
        var n = 0L
        while (true) {
            val k = masuk.read(b)
            if (k < 0) return n
            n += k
            if (n > maks) throw IOException("Berkasnya terlalu besar.")
            keluar.write(b, 0, k)
        }
    }
}
