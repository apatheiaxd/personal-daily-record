package com.hadi.workspace

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Pembersihan sekali jalan untuk 8.0.0 (21 Nov 2026, perintah Hadi: aplikasi
 * tinggal Catatan, data fitur yang dihapus ikut dihapus saat update).
 *
 * Kelas pengingat, alarm sholat, dan pengingat task sudah tidak ada di APK
 * ini, jadi alarm yang terlanjur terpasang di AlarmManager tak bisa dicabut
 * lewat kelasnya lagi. Ia dicabut dengan Intent yang menyebut nama kelasnya
 * sebagai teks: PendingIntent dicocokkan lewat komponen, aksi, dan kode
 * permintaan, bukan lewat keberadaan kelasnya.
 *
 * Yang dibersihkan: tiga alarm, tiga berkas SharedPreferences, kanal
 * notifikasi milik fitur yang dihapus (rekaman tidak), notifikasi yang masih
 * tampil, dan folder gambar latar Personalitas. Data/Catatan tidak disentuh;
 * sisi Dart (Store.pangkasFiturLama) membersihkan folder Data miliknya.
 */
object PangkasFiturLama {
    private const val PREF = "pdr_pangkas"
    private const val KUNCI = "versi8"

    fun jalankan(ctx: Context) {
        val p = ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE)
        if (p.getBoolean(KUNCI, false)) return
        try {
            cabutAlarm(ctx, "com.hadi.workspace.PengingatReceiver", 4201, "com.hadi.workspace.NYALA")
            cabutAlarm(ctx, "com.hadi.workspace.SholatReceiver", 4701, null)
            cabutAlarm(ctx, "com.hadi.workspace.PengingatTugasReceiver", 13001, null)
        } catch (_: Throwable) {
        }
        for (nama in listOf("workspace_pengingat", "workspace_tugas", "workspace_sholat")) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    ctx.deleteSharedPreferences(nama)
                } else {
                    ctx.getSharedPreferences(nama, Context.MODE_PRIVATE).edit().clear().commit()
                }
            } catch (_: Throwable) {
            }
        }
        try {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancelAll()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                for (k in nm.notificationChannels) {
                    if (k.id.startsWith("workspace_")) nm.deleteNotificationChannel(k.id)
                }
            }
        } catch (_: Throwable) {
        }
        try {
            java.io.File(ctx.getExternalFilesDir(null), "Latar").deleteRecursively()
        } catch (_: Throwable) {
        }
        p.edit().putBoolean(KUNCI, true).apply()
    }

    private fun cabutAlarm(ctx: Context, kelas: String, req: Int, aksi: String?) {
        val i = Intent().setClassName(ctx.packageName, kelas)
        if (aksi != null) i.action = aksi
        var flags = PendingIntent.FLAG_NO_CREATE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        val pi = PendingIntent.getBroadcast(ctx, req, i, flags) ?: return
        (ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pi)
        pi.cancel()
    }
}
