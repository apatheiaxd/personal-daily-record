package com.hadi.workspace

import android.content.Context
import java.io.File

/**
 * Keadaan rekam lokasi di HP ini. Yang rahasia (token) ada di [Brankas]; titik
 * yang belum terkirim ada di noBackupFilesDir.
 */
object LokasiSimpan {
    private const val TOKEN = "lokasi"
    private fun p(c: Context) = c.getSharedPreferences("lokasi", Context.MODE_PRIVATE)

    private var antre: AntreTitik? = null

    @Synchronized
    fun antrean(c: Context): AntreTitik =
        antre ?: AntreTitik(File(c.applicationContext.noBackupFilesDir, "lokasi_antre.txt")).also { antre = it }

    fun token(c: Context): String? = Brankas.baca(c, TOKEN)
    fun alamat(c: Context): String = p(c).getString("alamat", "") ?: ""
    fun tersambung(c: Context): Boolean = alamat(c).isNotEmpty() && token(c) != null

    fun sambung(c: Context, alamat: String, token: String) {
        Brankas.simpan(c, TOKEN, token)
        antrean(c).kosongkan()
        p(c).edit().clear().putString("alamat", alamat).commit()
    }

    /** [dicabut]: server yang memutus, bukan pemiliknya di layar ini. */
    fun putus(c: Context, dicabut: Boolean) {
        Brankas.hapus(c, TOKEN)
        antrean(c).kosongkan()
        val alamat = alamat(c)
        p(c).edit().clear().putString("alamat", alamat).putBoolean("dicabut", dicabut).commit()
    }

    fun dicabut(c: Context) = p(c).getBoolean("dicabut", false)

    // ── setelan: nilai server, ditimpa perubahan dari HP yang belum sampai ──
    //
    // Menekan Jeda harus berlaku SEKETIKA di HP ini, juga saat tak ada
    // jaringan. Perubahannya dititipkan sampai server menerimanya.

    private fun tundaJeda(c: Context): Boolean? =
        if (p(c).contains("tunda_jeda")) p(c).getBoolean("tunda_jeda", false) else null

    private fun tundaSelang(c: Context): Int? =
        if (p(c).contains("tunda_selang")) p(c).getInt("tunda_selang", 2) else null

    fun jeda(c: Context): Boolean = tundaJeda(c) ?: p(c).getBoolean("jeda", false)
    fun selang(c: Context): Int = (tundaSelang(c) ?: p(c).getInt("selang", 2)).coerceIn(1, 60)
    fun tunda(c: Context): Pair<Boolean?, Int?> = tundaJeda(c) to tundaSelang(c)

    @Synchronized
    fun ubah(c: Context, jeda: Boolean?, selang: Int?) {
        val e = p(c).edit()
        if (jeda != null) e.putBoolean("tunda_jeda", jeda)
        if (selang != null) e.putInt("tunda_selang", selang)
        e.commit()
    }

    /** Server menerima [terkirim]. Yang diubah lagi sementara itu tetap menunggu. */
    @Synchronized
    fun sampai(c: Context, terkirim: Pair<Boolean?, Int?>) {
        val e = p(c).edit()
        if (terkirim.first != null && terkirim.first == tundaJeda(c)) e.remove("tunda_jeda")
        if (terkirim.second != null && terkirim.second == tundaSelang(c)) e.remove("tunda_selang")
        e.commit()
    }

    @Synchronized
    fun dariServer(c: Context, j: JawabLokasi) {
        p(c).edit().putBoolean("jeda", j.jeda == true).putInt("selang", j.selang ?: 2)
            .putLong("kirimTerakhir", System.currentTimeMillis()).commit()
    }

    fun titikTerakhir(c: Context) = p(c).getLong("titikTerakhir", 0)
    fun kirimTerakhir(c: Context) = p(c).getLong("kirimTerakhir", 0)
    fun kodeTerakhir(c: Context) = p(c).getInt("kode", 200)

    fun catatTitik(c: Context, ms: Long) = p(c).edit().putLong("titikTerakhir", ms).apply()
    fun catatKode(c: Context, kode: Int) = p(c).edit().putInt("kode", kode).apply()
}
