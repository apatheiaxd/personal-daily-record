package com.hadi.workspace

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorManager
import android.hardware.TriggerEvent
import android.hardware.TriggerEventListener
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.content.ContextCompat
import java.util.concurrent.Executors

/**
 * Perekam lokasi: layanan latar depan jenis `location`.
 *
 * ```
 * GERAK    satu titik tiap `selang` menit
 *   | sepuluh menit di tempat yang sama
 * DIAM     pencarian lokasi MATI; bangun oleh sensor gerak bermakna, lokasi
 *          yang diminta aplikasi lain, atau detak berkala (PERIKSA)
 * JEDA     tidak merekam apa pun, hanya bertanya apakah jeda sudah dicabut
 * ```
 *
 * Koordinat dan token tidak pernah ditulis ke log.
 */
class LokasiService : Service(), LocationListener {
    enum class Mode { MATI, GERAK, DIAM, PERIKSA, JEDA }

    companion object {
        const val AKSI_MULAI = "lokasi.mulai"
        const val AKSI_DETAK = "com.hadi.workspace.LOKASI_DETAK"
        const val AKSI_SEGAR = "lokasi.segar"
        private const val KANAL = "lokasi_jalan"
        private const val KANAL_KABAR = "lokasi_kabar"
        private const val ID_NOTIF = 9401
        private const val ID_KABAR = 9402
        private const val MENIT = 60_000L
        private const val KIRIM_TIAP = 15 * MENIT
        private const val DETAK_DIAM = 3 * 60 * MENIT

        @Volatile
        var jalan = false
            private set

        fun punyaIzin(c: Context, izin: String) =
            ContextCompat.checkSelfPermission(c, izin) == PackageManager.PERMISSION_GRANTED

        fun izinLokasi(c: Context) = punyaIzin(c, Manifest.permission.ACCESS_FINE_LOCATION)

        fun izinSelalu(c: Context) = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            punyaIzin(c, Manifest.permission.ACCESS_BACKGROUND_LOCATION)

        /**
         * Nyalakan, atau sampaikan [aksi] ke yang sudah menyala.
         *
         * Izinnya diperiksa DULU: Android 14+ melempar galat bila layanan jenis
         * location dimulai tanpa izin, dan dari latar ia menuntut izin
         * "sepanjang waktu".
         */
        fun nyalakan(c: Context, aksi: String, dariLayar: Boolean = false): Boolean {
            if (!LokasiSimpan.tersambung(c) || !izinLokasi(c)) return false
            if (!jalan && !dariLayar && !izinSelalu(c)) return false
            return try {
                ContextCompat.startForegroundService(
                    c, Intent(c, LokasiService::class.java).setAction(aksi)
                )
                true
            } catch (e: Exception) {
                false
            }
        }

        fun matikan(c: Context) {
            detakNiat(c, PendingIntent.FLAG_NO_CREATE)?.let {
                (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(it)
            }
            c.stopService(Intent(c, LokasiService::class.java))
        }

        private fun detakNiat(c: Context, tambahan: Int): PendingIntent? = PendingIntent.getBroadcast(
            c, 0, Intent(c, LokasiPenerima::class.java).setAction(AKSI_DETAK),
            PendingIntent.FLAG_IMMUTABLE or tambahan
        )
    }

    private val utama = Handler(Looper.getMainLooper())
    private val jaringan = Executors.newSingleThreadExecutor()
    private val lm by lazy { getSystemService(Context.LOCATION_SERVICE) as LocationManager }
    private val sm by lazy { getSystemService(Context.SENSOR_SERVICE) as SensorManager }
    private val sensor: Sensor? by lazy { sm.getDefaultSensor(Sensor.TYPE_SIGNIFICANT_MOTION) }
    private val gerak = PenentuGerak()

    private var mode = Mode.MATI
    private var jangkar: Pair<Double, Double>? = null
    private var titikPada = 0L     // elapsedRealtime titik terakhir yang disimpan
    private var kabarPada = 0L     // elapsedRealtime lokasi layak terakhir yang diterima
    private var kirimPada = -KIRIM_TIAP
    private var selangPasang = 0
    private var hidup = true

    private val saatBergerak = object : TriggerEventListener() {
        override fun onTrigger(e: TriggerEvent?) {
            if (mode == Mode.DIAM || mode == Mode.PERIKSA) {
                terjaga(20_000)
                masukGerak(jangkar)
            }
        }
    }

    private val saatDaring = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            utama.post {
                if (hidup && SystemClock.elapsedRealtime() - kirimPada > 2 * MENIT) kirim()
            }
        }
    }

    private val batalPeriksa = Runnable { if (mode == Mode.PERIKSA) masukDiam() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        try {
            (getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager)
                .registerDefaultNetworkCallback(saatDaring)
        } catch (e: Exception) {
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!majuKeDepan()) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (!LokasiSimpan.tersambung(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        jalan = true
        if (mode == Mode.MATI) {
            terapkan()
            kirim()
        } else when (intent?.action) {
            AKSI_DETAK -> detak()
            AKSI_SEGAR -> {
                terapkan()
                kirim()
            }
        }
        return START_STICKY
    }

    /** Geseran dari daftar tugas tidak menghentikan perekaman. */
    override fun onTaskRemoved(rootIntent: Intent?) {}

    override fun onDestroy() {
        hidup = false
        jalan = false
        mode = Mode.MATI
        utama.removeCallbacksAndMessages(null)
        lepasLokasi()
        lepasSensor()
        try {
            (getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager)
                .unregisterNetworkCallback(saatDaring)
        } catch (e: Exception) {
        }
        jaringan.shutdown()
        super.onDestroy()
    }

    // ── keadaan ───────────────────────────────────────────────────────────

    /** Sesuaikan keadaan dengan jeda dan selang yang berlaku sekarang. */
    private fun terapkan() {
        if (!hidup) return
        val jeda = LokasiSimpan.jeda(this)
        when {
            jeda && mode != Mode.JEDA -> masukJeda()
            !jeda && (mode == Mode.JEDA || mode == Mode.MATI) -> masukGerak(null)
            mode == Mode.GERAK && selangPasang != LokasiSimpan.selang(this) -> pasangLokasi()
        }
    }

    private fun masukGerak(dari: Pair<Double, Double>?) {
        utama.removeCallbacks(batalPeriksa)
        lepasSensor()
        mode = Mode.GERAK
        gerak.mulai(dari)
        kabarPada = SystemClock.elapsedRealtime()
        // Titik pertama sesudah bangun selalu disimpan: ia yang menutup singgah.
        titikPada = 0
        pasangLokasi()
        pasangDetak(15 * MENIT)
        notif()
    }

    private fun masukDiam() {
        utama.removeCallbacks(batalPeriksa)
        lepasLokasi()
        lepasSensor()
        mode = Mode.DIAM
        // Gratis: hanya menerima lokasi yang memang diminta aplikasi lain.
        minta(LocationManager.PASSIVE_PROVIDER, MENIT)
        val siaga = try {
            sensor?.let { sm.requestTriggerSensor(saatBergerak, it) } ?: false
        } catch (e: Exception) {
            false
        }
        // Tanpa sensor gerak, satu-satunya cara tahu sudah pergi adalah
        // memeriksa sendiri lebih sering.
        pasangDetak(if (siaga) 60 * MENIT else 15 * MENIT)
        notif()
    }

    private fun masukJeda() {
        utama.removeCallbacks(batalPeriksa)
        lepasLokasi()
        lepasSensor()
        mode = Mode.JEDA
        jangkar = null
        pasangDetak(30 * MENIT)
        notif()
    }

    private fun detak() {
        terjaga(60_000)
        when (mode) {
            Mode.GERAK -> {
                // Lama tak ada lokasi (di dalam gedung, atau lokasi HP mati):
                // berhenti mencari dulu supaya baterai tidak terkuras.
                if (SystemClock.elapsedRealtime() - kabarPada > maxOf(20 * MENIT, 3 * selangPasang * MENIT)) {
                    masukDiam()
                } else {
                    pasangDetak(15 * MENIT)
                }
            }
            Mode.DIAM -> {
                mode = Mode.PERIKSA
                pasangCari(1000)
                utama.postDelayed(batalPeriksa, 40_000)
            }
            Mode.JEDA -> pasangDetak(30 * MENIT)
            else -> {}
        }
        if (mode == Mode.JEDA || SystemClock.elapsedRealtime() - kirimPada >= KIRIM_TIAP - MENIT) kirim()
    }

    // ── lokasi ────────────────────────────────────────────────────────────

    override fun onLocationChanged(l: Location) {
        if (!hidup || !l.hasAccuracy() || l.accuracy > 150f) return
        val kini = SystemClock.elapsedRealtime()
        val umur = kini - l.elapsedRealtimeNanos / 1_000_000
        if (umur > 2 * MENIT) return   // lokasi lama dari ingatan sistem
        val t = System.currentTimeMillis() - maxOf(0, umur)

        when (mode) {
            Mode.GERAK -> {
                kabarPada = kini
                if (titikPada > 0 && kini - titikPada < selangPasang * MENIT * 6 / 10) return
                simpan(l, t, kini)
                if (gerak.titik(t / 1000, l.latitude, l.longitude, l.accuracy)) {
                    jangkar = l.latitude to l.longitude
                    masukDiam()
                    kirim()
                } else if (kini - kirimPada >= KIRIM_TIAP) {
                    kirim()
                }
            }
            Mode.DIAM, Mode.PERIKSA -> {
                val j = jangkar
                if (j == null || jarakMeter(j.first, j.second, l.latitude, l.longitude) > 100 + l.accuracy / 2) {
                    masukGerak(null)
                    onLocationChanged(l)
                } else if (mode == Mode.PERIKSA) {
                    if (kini - titikPada >= DETAK_DIAM) {
                        simpan(l, t, kini)
                        kirim()
                    }
                    masukDiam()
                }
            }
            else -> {}
        }
    }

    private fun simpan(l: Location, t: Long, kini: Long) {
        try {
            LokasiSimpan.antrean(this).tambah(t / 1000, l.latitude, l.longitude, l.accuracy.toInt())
            LokasiSimpan.catatTitik(this, t)
            titikPada = kini
        } catch (e: Exception) {
            // Penyimpanan penuh: titik ini hilang, perekamannya tetap jalan.
        }
    }

    // Wajib ada di Android 10 ke bawah; bawaan antarmukanya belum ada di sana.
    override fun onProviderEnabled(provider: String) {}
    override fun onProviderDisabled(provider: String) {}

    @Deprecated("Dipanggil Android lama")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

    private fun pasangLokasi() {
        selangPasang = LokasiSimpan.selang(this)
        pasangCari(selangPasang * MENIT)
    }

    private fun pasangCari(jarakMs: Long) {
        lepasLokasi()
        val ada = lm.allProviders
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && LocationManager.FUSED_PROVIDER in ada) {
            minta(LocationManager.FUSED_PROVIDER, jarakMs)
        } else {
            for (p in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
                if (p in ada) minta(p, jarakMs)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun minta(penyedia: String, jarakMs: Long) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && penyedia == LocationManager.FUSED_PROVIDER) {
                lm.requestLocationUpdates(
                    penyedia,
                    LocationRequest.Builder(jarakMs)
                        .setQuality(LocationRequest.QUALITY_HIGH_ACCURACY)
                        .setMinUpdateIntervalMillis(jarakMs / 2)
                        .build(),
                    mainExecutor, this
                )
            } else {
                lm.requestLocationUpdates(penyedia, jarakMs, 0f, this, Looper.getMainLooper())
            }
        } catch (e: Exception) {
            // Izinnya dicabut di tengah jalan, atau penyedianya tak ada.
            // Layar Rekam lokasi yang menampilkan sebabnya.
        }
    }

    private fun lepasLokasi() {
        try {
            lm.removeUpdates(this)
        } catch (e: Exception) {
        }
    }

    private fun lepasSensor() {
        try {
            sensor?.let { sm.cancelTriggerSensor(saatBergerak, it) }
        } catch (e: Exception) {
        }
    }

    // ── kirim ─────────────────────────────────────────────────────────────

    private fun kirim() {
        if (!hidup) return
        kirimPada = SystemClock.elapsedRealtime()
        terjaga(60_000)
        val c = applicationContext
        try {
            jaringan.execute {
                val token = LokasiSimpan.token(c) ?: return@execute
                val k = KirimLokasi(LokasiSimpan.alamat(c), token)

                // Perubahan dari HP didahulukan, supaya jawaban sesudahnya
                // sudah memuatnya.
                val tunda = LokasiSimpan.tunda(c)
                var j: JawabLokasi? = null
                if (tunda.first != null || tunda.second != null) {
                    j = k.setel(tunda.first, tunda.second)
                    if (j.sah) {
                        LokasiSimpan.sampai(c, tunda)
                        LokasiSimpan.dariServer(c, j)
                    }
                }
                if (j?.kode != 401) j = k.habiskan(LokasiSimpan.antrean(c))
                LokasiSimpan.catatKode(c, j.kode)
                if (j.sah) LokasiSimpan.dariServer(c, j)

                val dicabut = j.kode == 401
                // Tersambung ulang sementara permintaan ini berjalan: jawaban
                // untuk token lama tidak boleh menghapus yang baru.
                utama.post {
                    if (!hidup || LokasiSimpan.token(c) != token) return@post
                    if (dicabut) diputusServer() else terapkan()
                }
            }
        } catch (e: java.util.concurrent.RejectedExecutionException) {
        }
    }

    private fun diputusServer() {
        LokasiSimpan.putus(this, dicabut = true)
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(KANAL_KABAR, "Kabar rekam lokasi", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        nm.notify(
            ID_KABAR,
            pembangun(KANAL_KABAR)
                .setContentTitle("Rekam lokasi berhenti")
                .setContentText("HP ini perlu disambungkan lagi di Settings.")
                .setAutoCancel(true)
                .build()
        )
        matikan(this)
    }

    // ── pembantu ──────────────────────────────────────────────────────────

    private fun pasangDetak(ms: Long) {
        val a = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        detakNiat(this, PendingIntent.FLAG_UPDATE_CURRENT)?.let {
            a.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + ms, it
            )
        }
    }

    /** Tahan CPU sebentar. Selalu berbatas waktu, jadi tak bisa bocor. */
    private fun terjaga(ms: Long) {
        try {
            (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "workspace:lokasi").acquire(ms)
        } catch (e: Exception) {
        }
    }

    private fun pembangun(kanal: String): Notification.Builder {
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, kanal)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        return b.setSmallIcon(R.drawable.ic_notif).setContentIntent(
            PendingIntent.getActivity(
                this, 0,
                Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE
            )
        )
    }

    private fun isiNotif(): Notification {
        val jeda = LokasiSimpan.jeda(this)
        return pembangun(KANAL)
            .setContentTitle(if (jeda) "Rekam lokasi dijeda" else "Merekam lokasi")
            .setContentText(
                if (jeda) "Lanjutkan lewat Settings."
                else "Jeda atau ubah selangnya lewat Settings."
            )
            .setOngoing(true)
            .setShowWhen(false)
            .build()
    }

    private fun notif() {
        try {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(ID_NOTIF, isiNotif())
        } catch (e: Exception) {
        }
    }

    private fun majuKeDepan(): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val k = NotificationChannel(KANAL, "Rekam lokasi", NotificationManager.IMPORTANCE_LOW)
            k.setShowBadge(false)
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(k)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ID_NOTIF, isiNotif(), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        } else {
            startForeground(ID_NOTIF, isiNotif())
        }
        true
    } catch (e: Exception) {
        false
    }
}
