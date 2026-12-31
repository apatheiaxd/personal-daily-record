package com.hadi.workspace

import java.io.InputStream
import java.net.InetAddress
import java.net.ServerSocket
import kotlin.concurrent.thread

class Minta(val cara: String, val jalur: String, val kepala: Map<String, String>, val badan: String)
class Balas(val kode: Int, val badan: ByteArray = ByteArray(0), val kepala: Map<String, String> = emptyMap())

/** Server HTTP secukupnya untuk uji; milik JDK tidak terlihat dari uji Android. */
class ServerUji(private val jawab: (Minta) -> Balas) {
    private val s = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
    val alamat get() = "http://127.0.0.1:${s.localPort}"

    init {
        thread(isDaemon = true) {
            while (!s.isClosed) {
                val k = try {
                    s.accept()
                } catch (e: Exception) {
                    break
                }
                k.use {
                    val masuk = it.getInputStream().buffered()
                    val awal = baris(masuk).split(" ")
                    if (awal.size < 2) return@use
                    val kepala = generateSequence { baris(masuk).ifEmpty { null } }
                        .associate { b -> b.substringBefore(":").lowercase() to b.substringAfter(":").trim() }
                    val n = kepala["content-length"]?.toInt() ?: 0
                    val badan = ByteArray(n)
                    var baca = 0
                    while (baca < n) baca += masuk.read(badan, baca, n - baca).also { r -> check(r > 0) }
                    val b = jawab(Minta(awal[0], awal[1], kepala, String(badan)))
                    val keluar = it.getOutputStream()
                    val tambahan = b.kepala.entries.joinToString("") { (a, c) -> "$a: $c\r\n" }
                    keluar.write("HTTP/1.1 ${b.kode} X\r\nContent-Length: ${b.badan.size}\r\nConnection: close\r\n$tambahan\r\n".toByteArray())
                    keluar.write(b.badan)
                    keluar.flush()
                }
            }
        }
    }

    fun tutup() = s.close()

    private fun baris(m: InputStream): String {
        val b = StringBuilder()
        while (true) {
            val c = m.read()
            if (c < 0 || c == '\n'.code) break
            if (c != '\r'.code) b.append(c.toChar())
        }
        return b.toString()
    }
}
