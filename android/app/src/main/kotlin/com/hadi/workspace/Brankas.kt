package com.hadi.workspace

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Tempat rahasia kecil: token lokasi dan kunci API AI.
 *
 * Isinya disandikan dengan kunci yang tinggal di Android Keystore dan ditaruh
 * di noBackupFilesDir, jadi tidak ikut cadangan otomatis, tidak ada di folder
 * Data yang bisa disalin lewat kabel, dan tidak ada di berkas Backup aplikasi.
 */
object Brankas {
    private const val ALIAS = "pdr_brankas"

    private fun berkas(c: Context, nama: String) =
        File(c.noBackupFilesDir, "brankas_" + nama.filter { it.isLetterOrDigit() } + ".bin")

    private fun kunci(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(
                    ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build()
            )
            generateKey()
        }
    }

    @Synchronized
    fun simpan(c: Context, nama: String, isi: String) {
        val s = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, kunci()) }
        val b = s.doFinal(isi.toByteArray(Charsets.UTF_8))
        berkas(c, nama).writeBytes(byteArrayOf(s.iv.size.toByte()) + s.iv + b)
    }

    /** null = belum ada, atau kuncinya sudah tidak berlaku. */
    @Synchronized
    fun baca(c: Context, nama: String): String? = try {
        val f = berkas(c, nama)
        if (!f.exists()) null else {
            val b = f.readBytes()
            val n = b[0].toInt()
            val s = Cipher.getInstance("AES/GCM/NoPadding")
            s.init(Cipher.DECRYPT_MODE, kunci(), GCMParameterSpec(128, b, 1, n))
            String(s.doFinal(b, 1 + n, b.size - 1 - n), Charsets.UTF_8)
        }
    } catch (e: Exception) {
        null
    }

    @Synchronized
    fun hapus(c: Context, nama: String) {
        berkas(c, nama).delete()
    }
}
