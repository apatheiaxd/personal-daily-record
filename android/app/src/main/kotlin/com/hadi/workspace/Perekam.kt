package com.hadi.workspace

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import java.io.File

/**
 * Perekam & pemutar suara untuk blok Catatan.
 *
 * ## Kenapa ditulis sendiri, bukan memakai paket dari pub.dev
 *
 * Aplikasi ini sengaja miskin dependensi — satu-satunya paket non-Flutter yang
 * dipakai adalah `crypto` (mengaduk PIN) dan `path_provider`. Yang dibutuhkan
 * di sini cuma dua kelas bawaan Android yang stabil sejak API 16, dan pola
 * MethodChannel-nya sudah dipakai tiga kali di aplikasi ini (alarm, biometrik,
 * nada). Menambah paket berarti menambah sesuatu yang harus diikuti
 * versinya seumur proyek demi menghemat sekitar seratus baris.
 *
 * ## Bentuk berkas
 *
 * AAC di dalam wadah MPEG-4 (`.m4a`), 44.1 kHz mono, 96 kbps. Ini pilihan
 * sadar untuk isi berupa SUARA ORANG di ruang kuliah:
 *
 * - mono, bukan stereo — sumber suaranya satu, dan stereo menggandakan ukuran
 *   berkas tanpa menambah satu pun informasi yang berguna
 * - 96 kbps sudah bening untuk ucapan; kuliah 90 menit ≈ 65 MB
 * - `.m4a` bisa dibuka pemutar mana pun DAN diterima whisper tanpa dikonversi
 *   lebih dulu, yang penting karena transkripnya memang dikerjakan di laptop
 */
class Perekam(private val ctx: Context) {

    private var rec: MediaRecorder? = null
    private var player: MediaPlayer? = null

    /** Kapan rekaman berjalan dimulai — dipakai menghitung durasi sendiri. */
    private var mulaiPada = 0L

    /** Berkas yang sedang ditulis, supaya bisa dihapus kalau dibatalkan. */
    private var berkasJalan: String? = null

    val sedangMerekam: Boolean get() = rec != null

    /**
     * Mulai merekam ke [jalur]. Melempar kalau perangkatnya menolak.
     *
     * Folder induknya dibuat kalau belum ada: jalurnya datang dari Dart yang
     * menyusunnya dari nama blok, dan blok yang baru dibuat belum punya folder.
     */
    fun mulai(jalur: String) {
        berhentiPaksa()

        val f = File(jalur)
        f.parentFile?.mkdirs()

        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(ctx)
        } else {
            @Suppress("DEPRECATION") MediaRecorder()
        }
        r.setAudioSource(MediaRecorder.AudioSource.MIC)
        r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
        r.setAudioChannels(1)
        r.setAudioSamplingRate(44100)
        r.setAudioEncodingBitRate(96000)
        r.setOutputFile(jalur)
        r.prepare()
        r.start()

        rec = r
        berkasJalan = jalur
        mulaiPada = System.currentTimeMillis()
    }

    /**
     * Hentikan rekaman dan kembalikan durasinya dalam milidetik.
     *
     * Durasinya dihitung dari jam dinding, bukan dibaca dari berkasnya.
     * Membacanya berarti membuka MediaMetadataRetriever atas berkas yang baru
     * saja ditutup — dan pada sebagian perangkat berkas itu belum sepenuhnya
     * ter-flush, jadi jawabannya 0. Selisih jam dinding meleset paling banyak
     * beberapa puluh milidetik, dan itu tak berarti apa-apa untuk rekaman
     * berdurasi menit.
     */
    fun berhenti(): Long {
        val r = rec ?: return 0L
        val lama = System.currentTimeMillis() - mulaiPada
        try {
            r.stop()
        } catch (e: RuntimeException) {
            // stop() melempar dalam DUA keadaan yang sangat berbeda, dan versi
            // sebelumnya memperlakukan keduanya sama — menghapus berkasnya.
            // Itu menghancurkan rekaman kuliah 30 menit milik user, dan ini
            // catatan agar tak pernah terulang:
            //
            //   1. rekaman terlalu pendek (< ~1 detik) -> berkasnya memang
            //      kosong dan tak ada yang hilang kalau dibuang
            //   2. proses terganggu di tengah jalan (penghemat baterai OEM,
            //      sistem kehabisan memori) -> berkasnya berisi SEMUA audio
            //      yang sudah terekam, cuma header MP4-nya belum ditutup
            //
            // Yang kedua masih bisa diselamatkan di komputer (untrunc/ffmpeg),
            // dan pemiliknya memang menyalin berkas ke komputer. Menghapusnya
            // menutup satu-satunya jalan itu.
            //
            // Batas 8 KB: pada 96 kbps mono, satu detik ≈ 12 KB. Apa pun yang
            // lebih besar dari ini berisi suara sungguhan.
            val f = berkasJalan?.let { File(it) }
            val kecil = f == null || !f.exists() || f.length() < 8 * 1024
            if (kecil) f?.delete()
            r.release()
            rec = null
            berkasJalan = null
            // Durasi tetap dilaporkan kalau berkasnya besar — pemanggil butuh
            // tahu bahwa ADA yang terekam, walau penutupannya gagal.
            return if (kecil) 0L else lama
        }
        r.release()
        rec = null
        berkasJalan = null
        return lama
    }

    /** Buang rekaman yang sedang berjalan beserta berkasnya. */
    fun batal() {
        val j = berkasJalan
        berhentiPaksa()
        j?.let { File(it).delete() }
    }

    /**
     * Kenyaringan sesaat, 0..1. Dipakai menggambar denyut saat merekam.
     *
     * Bukan desibel sungguhan — [MediaRecorder.getMaxAmplitude] mengembalikan
     * puncak mentah 0..32767. Dipetakan lewat akar supaya perubahan di suara
     * lirih tetap terlihat; skala linier membuat ucapan biasa nyaris tak
     * menggerakkan apa pun.
     */
    fun nyaring(): Double {
        val r = rec ?: return 0.0
        return try {
            val a = r.maxAmplitude.coerceIn(0, 32767)
            Math.sqrt(a / 32767.0)
        } catch (e: Exception) {
            0.0
        }
    }

    private fun berhentiPaksa() {
        rec?.let {
            try {
                it.stop()
            } catch (e: Exception) {
                // Sudah berhenti atau belum pernah mulai — tak ada yang perlu
                // dilaporkan.
            }
            it.release()
        }
        rec = null
        berkasJalan = null
    }

    // ── pemutar ─────────────────────────────────────────────────────────────

    /** Berapa milidetik audio sudah diputar. */
    val posisi: Int get() = try { player?.currentPosition ?: 0 } catch (e: Exception) { 0 }

    val sedangMain: Boolean get() = try { player?.isPlaying == true } catch (e: Exception) { false }

    /** Putar [jalur] dari awal. Mengembalikan durasinya. */
    fun mainkan(jalur: String): Int {
        hentikan()
        val p = MediaPlayer()
        p.setDataSource(jalur)
        p.prepare()
        p.start()
        // Dilepas begitu selesai. Tanpa ini, MediaPlayer yang sudah habis tetap
        // memegang codec perangkat, dan memutar beberapa rekaman berturut-turut
        // akhirnya gagal tanpa galat yang jelas.
        p.setOnCompletionListener { hentikan() }
        player = p
        return p.duration
    }

    fun jeda() {
        try {
            player?.pause()
        } catch (e: Exception) {
        }
    }

    fun lanjut() {
        try {
            player?.start()
        } catch (e: Exception) {
        }
    }

    fun lompat(ms: Int) {
        try {
            player?.seekTo(ms)
        } catch (e: Exception) {
        }
    }

    fun hentikan() {
        player?.let {
            try {
                it.stop()
            } catch (e: Exception) {
            }
            it.release()
        }
        player = null
    }
}
