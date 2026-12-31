package com.hadi.workspace

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Layanan latar depan yang MEMEGANG rekaman berjalan.
 *
 * ## Kenapa layanan, bukan cukup di Activity
 *
 * Kuliah berlangsung 90 menit, dan selama itu layar akan mati, WhatsApp akan
 * dibuka, HP akan masuk saku. Kalau MediaRecorder tinggal di Activity, semua
 * kejadian itu berakhir sama: Android menutup akses mikrofon aplikasi yang
 * tak lagi di depan, lalu boleh membunuh prosesnya kapan saja. Yang tertinggal
 * berkas `.m4a` setengah tertulis yang tak bisa diputar sama sekali — dan
 * kegagalan itu baru ketahuan SESUDAH kuliahnya selesai.
 *
 * Layanan latar depan bertipe `microphone` adalah satu-satunya cara yang
 * didukung Android untuk terus merekam saat aplikasi tak terlihat. Notifikasi
 * yang menyertainya bukan efek samping yang ditoleransi, melainkan bagian dari
 * kesepakatan: pemakai berhak melihat bahwa mikrofonnya sedang hidup.
 *
 * ## Kenapa perekamnya statis
 *
 * Activity perlu memerintah perekam yang sama yang dipegang layanan ini
 * (berhenti, baca kenyaringan), dan mengikat layanan lewat `bindService` hanya
 * untuk itu berarti menunggu callback asinkron di tengah panggilan
 * MethodChannel yang harus menjawab segera. Mikrofon toh sumber daya tunggal
 * di perangkat — satu perekam untuk seluruh proses bukan pembatasan yang
 * ditambahkan, melainkan kenyataan yang diakui.
 */
class RekamService : Service() {

    companion object {
        private const val KANAL = "rekam_jalan"
        private const val ID_NOTIF = 9301

        const val AKSI_MULAI = "rekam.mulai"
        const val AKSI_BERHENTI = "rekam.berhenti"
        const val EXTRA_JALUR = "jalur"
        const val EXTRA_NAMA = "nama"

        /** Perekam yang sedang dipegang layanan. null = tak ada yang berjalan. */
        var perekam: Perekam? = null
            private set

        /** Durasi rekaman TERAKHIR yang selesai, milidetik. Dibaca Activity
         *  sesudah menyuruh berhenti. */
        var durasiTerakhir: Long = 0L

        /** Pesan galat rekaman terakhir, atau null kalau baik-baik saja. */
        var galatTerakhir: String? = null

        val jalan: Boolean get() = perekam?.sedangMerekam == true
    }

    /** Penahan CPU selama merekam.
     *
     *  Layanan latar depan menjaga aplikasinya tak dibunuh, tapi tak menjamin
     *  CPU tetap bangun saat layar mati. Encoder yang ikut tertidur
     *  menghasilkan berkas terpotong — dan itu baru ketahuan sesudah
     *  kuliahnya selesai. */
    private var jaga: android.os.PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            AKSI_MULAI -> {
                val jalur = intent.getStringExtra(EXTRA_JALUR)
                val nama = intent.getStringExtra(EXTRA_NAMA) ?: "Rekaman"
                if (jalur.isNullOrBlank()) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                // Notifikasi dipasang SEBELUM merekam. Android menuntut layanan
                // bertipe microphone sudah berstatus latar depan sebelum
                // menyentuh mikrofon; urutan terbalik langsung dilempar sebagai
                // SecurityException di Android 14+.
                majuKeDepan(nama)

                // Perekam yang MASIH hidup dihentikan lebih dulu.
                //
                // Ini penyebab berkas rekaman tumpang tindih, dan bekasnya
                // nyata: 27 Agustus 2026 ada empat rekaman yang saling
                // menimpa, tiga pasang tumpang tindih sampai sepuluh menit.
                //
                // Sebabnya: baris di bawah membuat Perekam BARU lalu menimpa
                // `perekam`. Yang lama tak pernah dihentikan — ia kehilangan
                // satu-satunya acuan yang menunjuknya, tapi MediaRecorder-nya
                // masih memegang mikrofon dan terus menulis, sampai entah
                // kapan pembersih memori Android menutupnya.
                //
                // `Perekam.mulai()` memang memanggil `berhentiPaksa()` di
                // awal, tapi itu hanya menyentuh perekam MILIKNYA SENDIRI —
                // dan objek yang baru dibuat isinya masih kosong. Penjaga itu
                // tak pernah kena. Penjaga yang benar letaknya di sini.
                perekam?.let { lama ->
                    if (lama.sedangMerekam) durasiTerakhir = lama.berhenti()
                }
                perekam = null

                try {
                    val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                    jaga = pm.newWakeLock(
                        android.os.PowerManager.PARTIAL_WAKE_LOCK,
                        "workspace:rekam"
                    ).apply {
                        setReferenceCounted(false)
                        // Batas 6 jam: penahan tanpa batas yang bocor karena
                        // satu jalur kode lupa melepasnya akan menghabiskan
                        // baterai sampai HP mati, dan sebabnya nyaris mustahil
                        // ditemukan. Kuliah terpanjang pun jauh di bawah ini.
                        acquire(6 * 60 * 60 * 1000L)
                    }
                    val p = Perekam(applicationContext)
                    p.mulai(jalur)
                    perekam = p
                    galatTerakhir = null
                } catch (e: Exception) {
                    galatTerakhir = e.message ?: "gagal mulai merekam"
                    perekam = null
                    lepasJaga()
                    stopSelf()
                }
            }

            AKSI_BERHENTI -> {
                durasiTerakhir = perekam?.berhenti() ?: 0L
                perekam = null
                lepasJaga()
                stopSelf()
            }
        }
        // START_NOT_STICKY: kalau sistem sampai membunuh layanan ini, rekamannya
        // sudah terputus dan menghidupkannya kembali tanpa berkas tujuan cuma
        // menghasilkan layanan kosong yang menyalakan notifikasi palsu.
        return START_NOT_STICKY
    }

    /**
     * Aplikasi digeser dari daftar tugas.
     *
     * Bawaannya: layanan ikut dimatikan. Di sini SENGAJA tidak — geseran itu
     * berarti "aku tak sedang melihat aplikasinya", bukan "berhenti merekam".
     * Membiarkan bawaannya berlaku membuat satu gerakan tak sengaja di layar
     * aplikasi-terkini mengakhiri rekaman kuliah tanpa peringatan apa pun.
     *
     * Notifikasinya tetap ada selama ini berlangsung, jadi rekaman tak pernah
     * benar-benar tersembunyi — pemiliknya selalu punya jalan menghentikannya.
     */
    override fun onTaskRemoved(rootIntent: Intent?) {
        if (jalan) return
        super.onTaskRemoved(rootIntent)
    }

    private fun lepasJaga() {
        try {
            jaga?.let { if (it.isHeld) it.release() }
        } catch (e: Exception) {
        }
        jaga = null
    }

    override fun onDestroy() {
        // Jaring pengaman: kalau layanan dimatikan tanpa lewat AKSI_BERHENTI,
        // rekamannya tetap ditutup rapi supaya berkasnya bisa diputar.
        if (perekam?.sedangMerekam == true) {
            durasiTerakhir = perekam?.berhenti() ?: 0L
        }
        perekam = null
        lepasJaga()
        super.onDestroy()
    }

    private fun majuKeDepan(nama: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // IMPORTANCE_LOW: notifikasinya wajib ada, tapi ia penanda keadaan —
            // bukan kabar yang perlu berbunyi. Bunyi tiap kali mulai merekam
            // justru ikut terekam.
            val k = NotificationChannel(KANAL, "Rekaman berjalan", NotificationManager.IMPORTANCE_LOW)
            k.setShowBadge(false)
            k.setSound(null, null)
            nm.createNotificationChannel(k)
        }

        val buka = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE
        )

        val n: Notification = Notification.Builder(
            this, if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) KANAL else ""
        )
            .setContentTitle("Merekam — $nama")
            .setContentText("Ketuk untuk kembali ke aplikasi")
            .setSmallIcon(android.R.drawable.presence_audio_online)
            .setOngoing(true)
            .setContentIntent(buka)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ID_NOTIF, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(ID_NOTIF, n)
        }
    }
}
