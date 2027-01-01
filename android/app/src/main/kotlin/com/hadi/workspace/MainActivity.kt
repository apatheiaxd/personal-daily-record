package com.hadi.workspace

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.annotation.NonNull
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Jembatan ke Android. Tiga urusan yang memang tak bisa dikerjakan Dart:
 *
 *   1. Pemilih file bawaan (Storage Access Framework) untuk impor JSON dan
 *      ekspor cadangan — lewat Intent langsung, bukan paket pihak ketiga,
 *      supaya aplikasi tak menambah dependensi hanya demi satu dialog.
 *   2. Rekaman suara, kamera, dan dokumen yang dibagikan ke blok Catatan.
 *      (Mesin pengingat dan alarm sholat dihapus di 8.0.0.)
 *   3. Sidik jari untuk kunci aplikasi. Sensornya milik sistem; Dart tak punya
 *      dan tak boleh punya jalan ke sana.
 *
 * Diturunkan dari FlutterFragmentActivity, BUKAN FlutterActivity: BiometricPrompt
 * menuntut sebuah FragmentActivity karena ia menampilkan dialognya sendiri
 * sebagai fragment. FlutterActivity biasa akan gagal di baris pembuatannya —
 * dan gagalnya saat berjalan, bukan saat kompilasi.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channel = "workspace/native"
    private val reqPickJson = 7101
    private val reqSaveJson = 7102
    private val reqTranskrip = 7391
    private val reqTimelinePilih = 7392
    private val reqTimelineSimpan = 7393
    private val reqKamera = 7105
    private val reqFotoGaleri = 7106

    /** Isi yang menunggu ditulis setelah user memilih lokasi simpan. */
    private var isiTertunda: String? = null

    /** Berkas yang menunggu disalin ke tempat yang dipilih pemiliknya. */
    private var berkasTertunda: java.io.File? = null

    /** Hasil pemilihan file baru tiba di onActivityResult, jauh setelah
     *  panggilan Dart-nya kembali — jadi `result`-nya dititipkan dulu. */
    private var pending: MethodChannel.Result? = null

    /** Ada BiometricPrompt yang sedang tampil. Lihat "biometrikMinta". */
    private var promptJalan = false

    /** Berkas tujuan jepretan kamera yang sedang berjalan.
     *
     *  Kamera menulis LANGSUNG ke berkas ini lewat URI yang kita berikan; ia
     *  tak mengembalikan gambarnya di Intent hasil. Jadi jalurnya harus
     *  diingat, kalau tidak hasil jepretannya tak bisa ditemukan lagi. */
    private var fotoTujuan: java.io.File? = null

    /** Folder tujuan saat menyalin foto dari galeri. */
    private var fotoFolder: String? = null

    /** Dokumen yang dibagikan ke aplikasi ini, sudah disalin ke cache dan
     *  menunggu dipilihkan bloknya.
     *
     *  Disalin SEKETIKA saat intent tiba, bukan disimpan sebagai URI. Izin
     *  baca URI dari lembar berbagi cuma dipinjamkan selama Activity yang
     *  menerimanya masih hidup — dan di antara "dibagikan" dan "user memilih
     *  blok" ada layar, gulir, dan kadang pikiran berubah. Salinan di cache
     *  tak punya masa berlaku. */
    private var dokMasuk: java.io.File? = null
    private var dokNama: String? = null

    /** Pemutar rekaman. HANYA pemutar — yang MEREKAM dipegang RekamService,
     *  karena rekaman harus terus berjalan saat aplikasi ditinggalkan dan
     *  Activity tak boleh jadi pemiliknya. */
    private val pemutar by lazy { Perekam(this) }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        PangkasFiturLama.jalankan(this)
        serapBagian(intent)
    }

    /**
     * Aplikasi sudah berjalan lalu dibagi berkas lagi.
     *
     * launchMode="singleTop" membuat Android MEMAKAI ULANG Activity yang ada
     * alih-alih membuat yang baru — jadi tanpa ini, berbagi yang kedua dan
     * seterusnya tak pernah sampai ke mana pun.
     */
    /** Pemutar dihentikan saat aplikasi ditinggalkan; PEREKAM tidak.
     *
     *  Bedanya disengaja. Memutar rekaman lama saat aplikasi tak terlihat tak
     *  ada gunanya dan cuma menahan codec. Merekam justru sebaliknya — seluruh
     *  gunanya ada saat HP masuk saku, dan itu yang dijaga RekamService. */
    override fun onPause() {
        super.onPause()
        pemutar.hentikan()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        serapBagian(intent)
    }

    /**
     * Ambil dokumen yang dibagikan, kalau memang intent-nya membawa satu.
     * Sejak 8.0.0 hanya dokumen (PDF/DOCX/PPT/XLS) untuk blok Catatan yang
     * diterima; impor teks dan JSON ke Koleksi dihapus.
     */
    private fun serapBagian(intent: Intent?) {
        if (intent == null) return
        val uri: Uri? = when (intent.action) {
            Intent.ACTION_SEND ->
                @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
            Intent.ACTION_VIEW -> intent.data
            else -> null
        }

        // Dokumen (PDF/DOCX/PPT/XLS) tak dibaca jadi teks — isinya biner dan
        // besarnya bisa puluhan megabyte. Ia langsung disalin ke cache, lalu
        // Dart yang menanyakan mau ditaruh di blok mana.
        if (uri != null && dokumen(intent, uri)) serapDokumen(uri)

    }

    /** Apakah yang dibagikan ini dokumen, bukan daftar tugas?
     *
     *  Diperiksa dari tipe DAN dari akhiran namanya. Tipe saja tak cukup:
     *  sebagian pengirim menandai .docx sebagai application/octet-stream, dan
     *  berkas itu akan salah masuk ke jalur impor JSON lalu ditolak dengan
     *  pesan yang membingungkan. */
    private fun dokumen(intent: Intent, uri: Uri): Boolean {
        val tipe = (intent.type ?: contentResolver.getType(uri) ?: "").lowercase()
        if (tipe == "application/pdf" ||
            tipe.contains("word") ||
            tipe.contains("powerpoint") ||
            tipe.contains("presentation") ||
            tipe.contains("excel") ||
            tipe.contains("spreadsheet") ||
            tipe.contains("officedocument")
        ) return true

        val nama = namaDari(uri).lowercase()
        return listOf(".pdf", ".doc", ".docx", ".ppt", ".pptx", ".xls", ".xlsx")
            .any { nama.endsWith(it) }
    }

    /** Nama tampil berkas di balik sebuah content:// URI. */
    private fun namaDari(uri: Uri): String {
        try {
            contentResolver.query(uri, null, null, null, null)?.use { c ->
                val i = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (i >= 0 && c.moveToFirst()) {
                    val n = c.getString(i)
                    if (!n.isNullOrBlank()) return n
                }
            }
        } catch (_: Exception) {
        }
        return uri.lastPathSegment?.substringAfterLast('/') ?: "berkas"
    }

    /** Salin dokumen yang dibagikan ke cache, supaya izinnya tak keburu habis. */
    private fun serapDokumen(uri: Uri) {
        try {
            val nama = namaDari(uri)
            val dir = java.io.File(cacheDir, "masuk")
            if (!dir.exists()) dir.mkdirs()
            // Isi lama dibersihkan: cache bukan tempat menumpuk, dan dokumen
            // yang batal dipilihkan blok tak boleh tinggal di sana selamanya.
            dir.listFiles()?.forEach { it.delete() }

            val tujuan = java.io.File(dir, nama)
            contentResolver.openInputStream(uri)?.use { masuk ->
                tujuan.outputStream().use { keluar -> masuk.copyTo(keluar) }
            } ?: return
            dokMasuk = tujuan
            dokNama = nama
        } catch (e: Exception) {
            dokMasuk = null
            dokNama = null
        }
    }

    override fun configureFlutterEngine(@NonNull engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            when (call.method) {
                // Ada sidik jari / wajah yang BENAR-BENAR sudah terdaftar?
                //
                // BIOMETRIC_WEAK, bukan STRONG. Yang dijaga di sini catatan
                // harian, bukan kunci kriptografi: menuntut sensor kelas kuat
                // akan mematikan pilihan ini di banyak HP kelas menengah yang
                // sensornya bekerja sempurna untuk keperluan ini.
                "biometrikAda" -> {
                    val bm = BiometricManager.from(this)
                    val bisa = bm.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_WEAK)
                    result.success(bisa == BiometricManager.BIOMETRIC_SUCCESS)
                }

                // Menampilkan dialog sidik jari sistem.
                //
                // Semua akhir yang bukan "berhasil" dijawab false, bukan error:
                // dibatalkan, tak dikenali, dan sensor sibuk sama artinya bagi
                // pemanggilnya — pintu tidak dibuka, silakan pakai PIN. Error
                // hanya akan memaksa Dart menangani cabang yang perlakuannya
                // sama persis.
                "biometrikMinta" -> {
                    // Satu prompt pada satu waktu. Dua BiometricPrompt yang
                    // hidup bersamaan membuat dialognya berkedip muncul-hilang,
                    // dan salah satu panggilannya tak pernah terjawab.
                    if (promptJalan) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    promptJalan = true

                    val judul = call.argument<String>("judul") ?: "Buka aplikasi"
                    val batal = call.argument<String>("batal") ?: "Pakai PIN"
                    // Dijawab paling banyak SEKALI. BiometricPrompt bisa
                    // memanggil onError sesudah onFailed, dan membalas dua kali
                    // ke satu MethodChannel.Result itu crash, bukan peringatan.
                    var sudah = false
                    fun jawab(nilai: Boolean) {
                        if (!sudah) {
                            sudah = true
                            promptJalan = false
                            result.success(nilai)
                        }
                    }

                    val prompt = BiometricPrompt(
                        this,
                        ContextCompat.getMainExecutor(this),
                        object : BiometricPrompt.AuthenticationCallback() {
                            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) = jawab(true)
                            override fun onAuthenticationError(kode: Int, pesan: CharSequence) = jawab(false)
                            // Sengaja TIDAK menjawab: satu jari yang tak
                            // terbaca bukan akhir percobaan, dan dialognya
                            // masih terbuka menunggu jari berikutnya.
                            override fun onAuthenticationFailed() {}
                        }
                    )
                    try {
                        prompt.authenticate(
                            BiometricPrompt.PromptInfo.Builder()
                                .setTitle(judul)
                                .setNegativeButtonText(batal)
                                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_WEAK)
                                .setConfirmationRequired(false)
                                .build()
                        )
                    } catch (e: Throwable) {
                        jawab(false)
                    }
                }

                "pickJson" -> {
                    if (pending != null) {
                        result.error("BUSY", "masih ada pemilihan berjalan", null)
                    } else {
                        pending = result
                        val i = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            // */* bukan application/json: sebagian file manager
                            // memberi tipe MIME lain untuk .json, dan filenya
                            // jadi tak bisa dipilih sama sekali.
                            .setType("*/*")
                            .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
                        try {
                            startActivityForResult(i, reqPickJson)
                        } catch (e: Throwable) {
                            pending = null
                            result.error("NO_PICKER", "Tak ada aplikasi pemilih file.", null)
                        }
                    }
                }
                // Simpan teks ke lokasi pilihan user (SAF). Dipakai ekspor
                // cadangan — file mendarat di luar folder aplikasi, jadi tetap
                // ada walau aplikasi di-uninstall.
                "saveJson" -> {
                    if (pending != null) {
                        result.error("BUSY", "masih ada operasi berjalan", null)
                    } else {
                        isiTertunda = call.argument<String>("isi")
                        pending = result
                        val i = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            // Jenisnya bisa ditentukan pemanggil. Ekspor
                            // keuangan menulis CSV, dan pemilih berkas yang
                            // dipaksa "application/json" membuat Android
                            // menyarankan nama berakhiran .json untuk berkas
                            // yang isinya bukan JSON.
                            .setType(call.argument<String>("mime") ?: "application/json")
                            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("nama") ?: "backup.json")
                        try {
                            startActivityForResult(i, reqSaveJson)
                        } catch (e: Throwable) {
                            pending = null
                            isiTertunda = null
                            result.error("NO_PICKER", "Tak ada aplikasi pemilih file.", null)
                        }
                    }
                }

                // ── dokumen yang dibagikan ─────────────────────────────
                //
                // TIDAK dikosongkan saat ditanyakan:
                // menyalinnya ke folder blok baru terjadi belakangan, sesudah
                // user memilih. Yang mengosongkan adalah dokSimpan/dokBuang.
                "dokMasuk" -> {
                    val f = dokMasuk
                    result.success(
                        if (f == null || !f.exists()) null
                        else mapOf(
                            "nama" to (dokNama ?: f.name),
                            "ukuran" to f.length()
                        )
                    )
                }

                // Pindahkan dokumen dari cache ke folder blok yang dipilih.
                "dokSimpan" -> {
                    val folder = call.argument<String>("folder")
                    val f = dokMasuk
                    if (folder.isNullOrBlank() || f == null || !f.exists()) {
                        result.error("kosong", "tak ada dokumen menunggu", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val dir = java.io.File(folder)
                        dir.mkdirs()
                        // Nama yang bentrok diberi akhiran angka, BUKAN
                        // ditimpa: dua berkas berbeda dengan nama sama itu
                        // wajar (Slide.pdf dari dua pertemuan), dan menimpa
                        // diam-diam menghapus yang lama tanpa jejak.
                        var tujuan = java.io.File(dir, f.name)
                        if (tujuan.exists()) {
                            val titik = f.name.lastIndexOf('.')
                            val pangkal = if (titik > 0) f.name.substring(0, titik) else f.name
                            val ekor = if (titik > 0) f.name.substring(titik) else ""
                            var n = 2
                            while (tujuan.exists()) {
                                tujuan = java.io.File(dir, pangkal + " (" + n + ")" + ekor)
                                n++
                            }
                        }
                        if (!f.renameTo(tujuan)) {
                            f.inputStream().use { masuk ->
                                tujuan.outputStream().use { keluar -> masuk.copyTo(keluar) }
                            }
                            f.delete()
                        }
                        dokMasuk = null
                        dokNama = null
                        result.success(mapOf(
                            "jalur" to tujuan.absolutePath,
                            "nama" to tujuan.name,
                            "ukuran" to tujuan.length()
                        ))
                    } catch (e: Exception) {
                        result.error("io", e.message ?: "gagal menyimpan", null)
                    }
                }

                "dokBuang" -> {
                    dokMasuk?.delete()
                    dokMasuk = null
                    dokNama = null
                    result.success(true)
                }

                // Buka berkas dengan aplikasi lain (pembaca PDF, Word, dll).
                "bukaBerkas" -> {
                    val jalur = call.argument<String>("jalur")
                    if (jalur.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val f = java.io.File(jalur)
                        if (!f.exists()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val u = androidx.core.content.FileProvider.getUriForFile(
                            this, packageName + ".berkas", f
                        )
                        val i = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(u, contentResolver.getType(u) ?: "*/*")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        startActivity(Intent.createChooser(i, "Buka dengan"))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }

                // ── foto ───────────────────────────────────────────────
                //
                // Memanggil aplikasi kamera bawaan, bukan membangun pratinjau
                // kamera sendiri. Kamera bawaan sudah menangani fokus, lampu
                // kilat, orientasi, dan HDR — hal-hal yang menentukan apakah
                // tulisan di papan tulis terbaca atau tidak, dan yang mustahil
                // ditandingi pratinjau seadanya.
                "fotoKamera" -> {
                    val jalur = call.argument<String>("jalur")
                    if (jalur.isNullOrBlank()) {
                        result.error("jalur", "jalur foto kosong", null)
                        return@setMethodCallHandler
                    }
                    if (pending != null) {
                        result.error("BUSY", "masih ada pengambilan berjalan", null)
                        return@setMethodCallHandler
                    }
                    val f = java.io.File(jalur)
                    f.parentFile?.mkdirs()
                    val uri = try {
                        androidx.core.content.FileProvider.getUriForFile(
                            this, packageName + ".berkas", f
                        )
                    } catch (e: Exception) {
                        result.error("provider", e.message ?: "berkas tak bisa dibagikan", null)
                        return@setMethodCallHandler
                    }
                    val i = Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE)
                        .putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                        .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    pending = result
                    fotoTujuan = f
                    try {
                        startActivityForResult(i, reqKamera)
                    } catch (e: Throwable) {
                        pending = null
                        fotoTujuan = null
                        result.error("NO_CAMERA", "Tak ada aplikasi kamera di HP ini.", null)
                    }
                }

                // Ambil foto yang SUDAH ada di galeri lalu salin ke folder blok.
                // Disalin, bukan disimpan sebagai URI: izin baca URI galeri
                // hilang sesudah HP restart, dan foto yang menghilang sendiri
                // adalah kegagalan yang mustahil ditebak user.
                "fotoGaleri" -> {
                    val folder = call.argument<String>("folder")
                    if (folder.isNullOrBlank()) {
                        result.error("folder", "folder tujuan kosong", null)
                        return@setMethodCallHandler
                    }
                    if (pending != null) {
                        result.error("BUSY", "masih ada pengambilan berjalan", null)
                        return@setMethodCallHandler
                    }
                    pending = result
                    fotoFolder = folder
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("image/*")
                        .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                    try {
                        startActivityForResult(i, reqFotoGaleri)
                    } catch (e: Throwable) {
                        pending = null
                        fotoFolder = null
                        result.error("NO_PICKER", "Tak ada aplikasi pemilih gambar.", null)
                    }
                }

                // ── rekaman suara ──────────────────────────────────────
                //
                // Izin mikrofon diminta di sini, tepat sebelum rekaman pertama
                // — bukan saat aplikasi dibuka. Permintaan yang datang tanpa
                // konteks hampir selalu ditolak, dan sekali ditolak permanen
                // Android tak akan menanyakannya lagi.
                "rekamIzin" -> {
                    val punya = ContextCompat.checkSelfPermission(
                        this, Manifest.permission.RECORD_AUDIO
                    ) == PackageManager.PERMISSION_GRANTED
                    if (!punya) {
                        ActivityCompat.requestPermissions(
                            this, arrayOf(Manifest.permission.RECORD_AUDIO), 102
                        )
                    }
                    result.success(punya)
                }

                "rekamMulai" -> {
                    val jalur = call.argument<String>("jalur")
                    if (jalur.isNullOrBlank()) {
                        result.error("jalur", "jalur rekaman kosong", null)
                        return@setMethodCallHandler
                    }
                    if (ContextCompat.checkSelfPermission(
                            this, Manifest.permission.RECORD_AUDIO
                        ) != PackageManager.PERMISSION_GRANTED
                    ) {
                        result.error("izin", "izin mikrofon belum diberikan", null)
                        return@setMethodCallHandler
                    }
                    RekamService.galatTerakhir = null
                    val i = Intent(this, RekamService::class.java)
                        .setAction(RekamService.AKSI_MULAI)
                        .putExtra(RekamService.EXTRA_JALUR, jalur)
                        .putExtra(RekamService.EXTRA_NAMA, call.argument<String>("nama") ?: "")
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(i)
                    } else {
                        startService(i)
                    }
                    result.success(true)
                }

                // Menghentikan layanan itu asinkron, jadi durasinya tak bisa
                // dikembalikan seketika. Dart menanyakannya lewat rekamJalan /
                // rekamDurasi sesudahnya.
                "rekamBerhenti" -> {
                    startService(
                        Intent(this, RekamService::class.java)
                            .setAction(RekamService.AKSI_BERHENTI)
                    )
                    result.success(true)
                }

                "rekamDurasi" -> result.success(RekamService.durasiTerakhir)
                "rekamGalat" -> result.success(RekamService.galatTerakhir)
                "rekamBatal" -> {
                    RekamService.perekam?.batal()
                    stopService(Intent(this, RekamService::class.java))
                    result.success(true)
                }
                "rekamNyaring" -> result.success(RekamService.perekam?.nyaring() ?: 0.0)
                "rekamJalan" -> result.success(RekamService.jalan)

                "mainMulai" -> {
                    val jalur = call.argument<String>("jalur")
                    if (jalur.isNullOrBlank()) {
                        result.error("jalur", "jalur kosong", null)
                        return@setMethodCallHandler
                    }
                    try {
                        result.success(pemutar.mainkan(jalur))
                    } catch (e: Exception) {
                        result.error("main", e.message ?: "gagal memutar", null)
                    }
                }

                "mainJeda" -> { pemutar.jeda(); result.success(true) }
                "mainLanjut" -> { pemutar.lanjut(); result.success(true) }
                "mainLompat" -> { pemutar.lompat(call.argument<Int>("ms") ?: 0); result.success(true) }
                "mainHenti" -> { pemutar.hentikan(); result.success(true) }
                "mainKeadaan" -> result.success(
                    mapOf("posisi" to pemutar.posisi, "main" to pemutar.sedangMain)
                )

                // Hapus berkas rekaman. Dilakukan di sisi native supaya Dart tak
                // perlu izin penyimpanan apa pun untuk berkas miliknya sendiri.
                "berkasHapus" -> {
                    val jalur = call.argument<String>("jalur")
                    result.success(
                        if (jalur.isNullOrBlank()) false
                        else java.io.File(jalur).let { if (it.exists()) it.delete() else false }
                    )
                }

                // Pindahkan folder rekaman saat nama blok berubah, supaya
                // folder yang diekspor tetap bernama sesuai bloknya.
                "berkasPindah" -> {
                    val dari = call.argument<String>("dari")
                    val ke = call.argument<String>("ke")
                    result.success(
                        if (dari.isNullOrBlank() || ke.isNullOrBlank()) false
                        else try {
                            val a = java.io.File(dari)
                            val b = java.io.File(ke)
                            b.parentFile?.mkdirs()
                            a.exists() && a.renameTo(b)
                        } catch (e: Exception) {
                            false
                        }
                    )
                }

                // Keadaan SEMUA izin sekaligus, dalam satu panggilan.
                //
                // Satu panggilan, bukan satu per izin: layar Izin menanyakan
                // semuanya tiap kali ia tampil dan tiap kali user kembali dari
                // Setelan, dan lima panggilan terpisah membuat daftarnya
                // berkedip terisi satu per satu.
                "izinKeadaan" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager

                    result.success(mapOf(
                        "mikrofon" to (ContextCompat.checkSelfPermission(
                            this, Manifest.permission.RECORD_AUDIO
                        ) == PackageManager.PERMISSION_GRANTED),

                        // Di bawah Android 13 notifikasi tak butuh izin runtime
                        // sama sekali — melaporkannya "belum" akan membuat user
                        // mengejar setelan yang tak ada.
                        "notifikasi" to (
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                                ContextCompat.checkSelfPermission(
                                    this, Manifest.permission.POST_NOTIFICATIONS
                                ) == PackageManager.PERMISSION_GRANTED
                            else NotificationManagerCompat.from(this).areNotificationsEnabled()
                        ),

                        "baterai" to pm.isIgnoringBatteryOptimizations(packageName)
                    ))
                }

                // Minta izin mikrofon dari layar Izin (bukan dari tombol rekam).
                "mintaIzinMikrofon" -> {
                    if (ContextCompat.checkSelfPermission(
                            this, Manifest.permission.RECORD_AUDIO
                        ) != PackageManager.PERMISSION_GRANTED
                    ) {
                        ActivityCompat.requestPermissions(
                            this, arrayOf(Manifest.permission.RECORD_AUDIO), 103
                        )
                    }
                    result.success(true)
                }

                // Layar "Autostart"/"Aplikasi latar belakang" milik OEM.
                //
                // Tak ada API resmi untuk ini, dan tiap pabrikan menaruhnya di
                // Activity dengan nama berbeda. Daftar di bawah dicoba satu per
                // satu; yang tak ada dilewati. Kalau semuanya gagal, layar
                // detail aplikasi dibuka sebagai jalan terakhir — dari sana
                // user masih bisa mencarinya sendiri.
                //
                // Ini yang paling menentukan apakah rekaman panjang selamat di
                // HP Xiaomi/Oppo/Vivo/Realme, dan justru yang paling tak
                // terlihat: tak ada dialog, tak ada permintaan, tak ada tanda
                // apa pun sampai rekamannya terputus.
                "bukaAutostart" -> {
                    val calon = listOf(
                        "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
                        "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
                        "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
                        "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
                        "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
                        "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager",
                        "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
                        "com.samsung.android.lool" to "com.samsung.android.sm.ui.battery.BatteryActivity",
                        "com.letv.android.letvsafe" to "com.letv.android.letvsafe.AutobootManageActivity",
                        "com.asus.mobilemanager" to "com.asus.mobilemanager.MainActivity"
                    )
                    for ((paket, kelas) in calon) {
                        val i = Intent().setComponent(android.content.ComponentName(paket, kelas))
                        if (i.resolveActivity(packageManager) != null && coba(i)) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                    }
                    // Jalan terakhir: layar detail aplikasi.
                    result.success(
                        coba(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.parse("package:$packageName"))
                        )
                    )
                }

                "mintaIzinNotif" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        ActivityCompat.requestPermissions(
                            this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 101
                        )
                    }
                    result.success(true)
                }

                // Dialog sistem "izinkan aplikasi mengabaikan optimasi baterai?"
                // Menentukan apakah rekaman panjang selamat saat HP menganggur.
                "mintaBebasBaterai" -> result.success(bukaBebasBaterai())

                "bukaSetelanApp" -> result.success(
                    coba(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.parse("package:$packageName"))
                    )
                )

                // ── rekam lokasi ───────────────────────────────────────
                "lokasiKeadaan" -> result.success(keadaanLokasi())

                "lokasiSambung" -> {
                    val alamat = call.argument<String>("alamat")
                    val token = call.argument<String>("token")
                    if (alamat.isNullOrBlank() || token.isNullOrBlank()) {
                        result.error("kosong", "alamat atau token kosong", null)
                        return@setMethodCallHandler
                    }
                    try {
                        LokasiService.matikan(this)
                        LokasiSimpan.sambung(this, alamat, token)
                        LokasiService.nyalakan(this, LokasiService.AKSI_MULAI, dariLayar = true)
                        result.success(keadaanLokasi())
                    } catch (e: Exception) {
                        result.error("simpan", "Sambungannya tidak bisa disimpan di HP ini.", null)
                    }
                }

                "lokasiPutus" -> {
                    LokasiService.matikan(this)
                    LokasiSimpan.putus(this, dicabut = false)
                    result.success(keadaanLokasi())
                }

                // Berlaku seketika di HP; sampai ke server saat ada jaringan.
                "lokasiSetel" -> {
                    LokasiSimpan.ubah(this, call.argument<Boolean>("jeda"), call.argument<Int>("selang"))
                    LokasiService.nyalakan(this, LokasiService.AKSI_SEGAR, dariLayar = true)
                    result.success(keadaanLokasi())
                }

                // Dipanggil tiap aplikasi dibuka: menghidupkan lagi perekam yang
                // sempat dimatikan sistem, dan mengambil setelan terbaru.
                "lokasiSegarkan" -> {
                    LokasiService.nyalakan(this, LokasiService.AKSI_SEGAR, dariLayar = true)
                    result.success(keadaanLokasi())
                }

                "lokasiMintaIzin" -> {
                    ActivityCompat.requestPermissions(
                        this, arrayOf(
                            Manifest.permission.ACCESS_FINE_LOCATION,
                            Manifest.permission.ACCESS_COARSE_LOCATION
                        ), 104
                    )
                    result.success(true)
                }

                "lokasiMintaSelalu" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        ActivityCompat.requestPermissions(
                            this, arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION), 105
                        )
                    }
                    result.success(true)
                }

                "lokasiSetelanHp" -> result.success(coba(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)))

                // ── pembaruan aplikasi ─────────────────────────────────
                "pembaruanCek" -> diLatar(result, "jaringan") { Pembaru.cek(this) }

                "pembaruanUnduh" -> {
                    val jalur = call.argument<String>("jalur") ?: ""
                    val sidik = call.argument<String>("sha256") ?: ""
                    val ukuran = call.argument<Number>("ukuran")?.toLong() ?: 0
                    diLatar(result, "unduh") { Pembaru.unduh(this, jalur, sidik, ukuran) }
                }

                "pembaruanMaju" -> result.success(Pembaru.terunduh())

                "pembaruanCadangkan" -> {
                    val nama = call.argument<String>("nama") ?: "cadangan.json"
                    val isi = call.argument<String>("isi") ?: ""
                    diLatar(result, "cadangan") { Pembaru.cadangkan(this, nama, isi) }
                }

                "pembaruanPasang" -> try {
                    result.success(Pembaru.pasang(this, call.argument<String>("jalur") ?: ""))
                } catch (e: Exception) {
                    result.error("pasang", e.message, null)
                }

                // ── rahasia: kunci API AI ("ai") dan sesi web ("sesi") ─
                "rahasiaSimpan" -> try {
                    val isi = call.argument<String>("isi") ?: ""
                    val nama = namaRahasia(call.argument<String>("nama"))
                    if (isi.isEmpty()) Brankas.hapus(this, nama) else Brankas.simpan(this, nama, isi)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("simpan", "Kuncinya tidak bisa disimpan di HP ini.", null)
                }

                "rahasiaBaca" -> result.success(
                    Brankas.baca(this, namaRahasia(call.argument<String>("nama")))
                )

                // ── sinkron ────────────────────────────────────────────
                // Data seluler, atau Wi-Fi yang ditandai berbayar.
                "jaringanBerbayar" -> result.success(
                    (getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager)
                        .isActiveNetworkMetered
                )

                "fotoMini" -> {
                    val jalur = call.argument<String>("jalur") ?: ""
                    diLatar(result, "foto") { fotoMini(jalur) }
                }

                // Berkas transkrip: isinya beserta namanya, karena tanggal dan
                // jam rekamannya sering tertulis di nama berkasnya.
                "pilihTranskrip" -> {
                    if (pending != null) {
                        result.error("BUSY", "masih ada pemilihan berjalan", null)
                    } else {
                        pending = result
                        try {
                            startActivityForResult(
                                Intent(Intent.ACTION_OPEN_DOCUMENT)
                                    .addCategory(Intent.CATEGORY_OPENABLE)
                                    .setType("*/*"),
                                reqTranskrip
                            )
                        } catch (e: Throwable) {
                            pending = null
                            result.error("NO_PICKER", "Tak ada aplikasi pemilih file.", null)
                        }
                    }
                }

                // ── Timeline Google Maps ───────────────────────────────
                //
                // Berkasnya puluhan MB, jadi disalin sebagai aliran dan yang
                // menyeberang ke Dart hanya jalurnya.
                "timelinePilih" -> pilih(
                    result, reqTimelinePilih,
                    Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("*/*")
                )

                "timelineSimpan" -> {
                    val f = java.io.File(call.argument<String>("jalur") ?: "")
                    if (f.parentFile != Timeline.folder(this) || !f.exists()) {
                        result.error("IO_FAILED", "Berkasnya tidak ada.", null)
                    } else {
                        if (pending == null) berkasTertunda = f
                        pilih(
                            result, reqTimelineSimpan,
                            Intent(Intent.ACTION_CREATE_DOCUMENT)
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .setType("application/json")
                                .putExtra(Intent.EXTRA_TITLE, "Timeline.json")
                        )
                    }
                }

                // Hanya Google Maps, supaya jalur ini tidak bisa dipakai
                // membuka alamat lain.
                "bukaPeta" -> {
                    val u = Uri.parse(call.argument<String>("url") ?: "")
                    result.success(
                        u.scheme == "https" && u.host == "www.google.com" &&
                            u.path?.startsWith("/maps/") == true && coba(Intent(Intent.ACTION_VIEW, u))
                    )
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun pilih(result: MethodChannel.Result, kode: Int, niat: Intent) {
        if (pending != null) {
            result.error("BUSY", "masih ada pemilihan berjalan", null)
            return
        }
        pending = result
        try {
            startActivityForResult(niat, kode)
        } catch (e: Throwable) {
            pending = null
            result.error("NO_PICKER", "Tak ada aplikasi pemilih file.", null)
        }
    }

    /** Hanya nama yang dikenal; token lokasi tidak bisa dibaca dari sisi Dart. */
    private fun namaRahasia(nama: String?): String = if (nama == "sesi") "sesi" else "ai"

    /** Pratinjau foto untuk web: JPEG paling besar 96 KB, arahnya sudah benar. */
    private fun fotoMini(jalur: String): ByteArray {
        val ukur = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeFile(jalur, ukur)
        val besar = maxOf(ukur.outWidth, ukur.outHeight)
        if (besar <= 0) throw IllegalStateException("bukan foto")
        val asal = android.graphics.BitmapFactory.decodeFile(
            jalur,
            android.graphics.BitmapFactory.Options().apply {
                inSampleSize = Integer.highestOneBit(maxOf(besar / 480, 1))
            }
        ) ?: throw IllegalStateException("bukan foto")
        val putar = try {
            when (android.media.ExifInterface(jalur).getAttributeInt(
                android.media.ExifInterface.TAG_ORIENTATION, 1
            )) { 6 -> 90f; 3 -> 180f; 8 -> 270f; else -> 0f }
        } catch (_: Exception) { 0f }
        val skala = minOf(480f / maxOf(asal.width, asal.height), 1f)
        val m = android.graphics.Matrix().apply { postScale(skala, skala); postRotate(putar) }
        val jadi = android.graphics.Bitmap.createBitmap(asal, 0, 0, asal.width, asal.height, m, true)
        for (mutu in intArrayOf(75, 55, 35)) {
            val o = java.io.ByteArrayOutputStream()
            jadi.compress(android.graphics.Bitmap.CompressFormat.JPEG, mutu, o)
            if (o.size() <= 96 * 1024) return o.toByteArray()
        }
        throw IllegalStateException("terlalu besar")
    }

    private fun namaBerkas(uri: Uri): String = try {
        contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (_: Exception) { null } ?: ""

    /** Kerja jaringan dan berkas besar, jawabannya kembali di utas utama. */
    private fun diLatar(result: MethodChannel.Result, galat: String, kerja: () -> Any) {
        Thread {
            val (nilai, sebab) = try {
                kerja() to null
            } catch (e: Exception) {
                null to (e.message ?: e.javaClass.simpleName)
            }
            runOnUiThread {
                if (sebab == null) result.success(nilai) else result.error(galat, sebab, null)
            }
        }.start()
    }

    private fun keadaanLokasi(): Map<String, Any> {
        val lm = getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
        val tunda = LokasiSimpan.tunda(this)
        return mapOf(
            "tersambung" to LokasiSimpan.tersambung(this),
            "dicabut" to LokasiSimpan.dicabut(this),
            "jalan" to LokasiService.jalan,
            "jeda" to LokasiSimpan.jeda(this),
            "selang" to LokasiSimpan.selang(this),
            "tunda" to (tunda.first != null || tunda.second != null),
            "antre" to LokasiSimpan.antrean(this).jumlah(),
            "titikTerakhir" to LokasiSimpan.titikTerakhir(this),
            "kirimTerakhir" to LokasiSimpan.kirimTerakhir(this),
            "kode" to LokasiSimpan.kodeTerakhir(this),
            "izin" to LokasiService.izinLokasi(this),
            "izinSelalu" to LokasiService.izinSelalu(this),
            "lokasiHidup" to androidx.core.location.LocationManagerCompat.isLocationEnabled(lm),
            "baterai" to bebasOptimasiBaterai(),
            "namaHp" to (Build.MANUFACTURER.replaceFirstChar { it.uppercase() } + " " + Build.MODEL).take(40)
        )
    }

    private fun coba(i: Intent): Boolean = try {
        startActivity(i); true
    } catch (e: Throwable) {
        false
    }

    private fun bebasOptimasiBaterai(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun bukaBebasBaterai(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        if (coba(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    .setData(Uri.parse("package:$packageName"))
            )
        ) return true
        // Sebagian ROM memblokir intent langsung ini; jatuh ke daftar umum.
        return coba(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == reqKamera) {
            val p = pending ?: return
            pending = null
            val f = fotoTujuan
            fotoTujuan = null
            if (resultCode != Activity.RESULT_OK || f == null || !f.exists() || f.length() == 0L) {
                // Dibatalkan: berkas kosong yang terlanjur dibuat ikut dibuang,
                // kalau tidak folder blok penuh berkas 0 byte yang tak bisa
                // dibuka apa pun.
                if (f != null && f.exists() && f.length() == 0L) f.delete()
                p.success(null)
                return
            }
            p.success(f.absolutePath)
            return
        }

        if (requestCode == reqFotoGaleri) {
            val p = pending ?: return
            pending = null
            val folder = fotoFolder
            fotoFolder = null
            if (resultCode != Activity.RESULT_OK || folder == null) {
                p.success(listOf<String>())
                return
            }
            val uris = mutableListOf<Uri>()
            data?.clipData?.let { c -> for (i in 0 until c.itemCount) uris.add(c.getItemAt(i).uri) }
            data?.data?.let { uris.add(it) }

            val dir = java.io.File(folder)
            if (!dir.exists()) dir.mkdirs()
            val hasil = mutableListOf<String>()
            for (u in uris) {
                try {
                    val tujuan = java.io.File(
                        dir, "salin_" + System.currentTimeMillis() + "_" + hasil.size + ".jpg"
                    )
                    contentResolver.openInputStream(u)?.use { masuk ->
                        tujuan.outputStream().use { keluar -> masuk.copyTo(keluar) }
                    } ?: continue
                    hasil.add(tujuan.absolutePath)
                } catch (_: Throwable) {
                    // Satu gambar gagal disalin tak boleh membatalkan sisanya.
                }
            }
            p.success(hasil)
            return
        }

        if (requestCode == reqTranskrip) {
            val p = pending ?: return
            pending = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                p.success(null)
                return
            }
            diLatar(p, "IO_FAILED") {
                val o = java.io.ByteArrayOutputStream()
                contentResolver.openInputStream(uri)?.use { masuk ->
                    val b = ByteArray(64 * 1024)
                    while (true) {
                        val n = masuk.read(b)
                        if (n < 0) break
                        o.write(b, 0, n)
                        if (o.size() > 20_000_000) throw IllegalStateException("Berkasnya terlalu besar.")
                    }
                } ?: throw IllegalStateException("File tak terbaca.")
                mapOf("nama" to namaBerkas(uri), "isi" to o.toString("UTF-8"))
            }
            return
        }

        if (requestCode == reqTimelinePilih || requestCode == reqTimelineSimpan) {
            val p = pending ?: return
            pending = null
            val f = berkasTertunda
            berkasTertunda = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                p.success(null)
            } else if (requestCode == reqTimelinePilih) {
                diLatar(p, "IO_FAILED") { Timeline.ambil(this, uri) }
            } else if (f != null) {
                diLatar(p, "IO_FAILED") { Timeline.simpan(this, f, uri) }
            } else {
                p.success(null)
            }
            return
        }

        if (requestCode != reqPickJson && requestCode != reqSaveJson) return

        val p = pending ?: return
        pending = null
        val tulis = isiTertunda
        isiTertunda = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            p.error("CANCELLED", "Tidak ada file dipilih.", null)
            return
        }
        try {
            if (requestCode == reqSaveJson) {
                contentResolver.openOutputStream(uri)?.use {
                    it.write((tulis ?: "").toByteArray(Charsets.UTF_8))
                } ?: throw IllegalStateException("File tak bisa ditulis.")
                p.success(true)
            } else {
                val isi = contentResolver.openInputStream(uri)?.use {
                    it.readBytes().toString(Charsets.UTF_8)
                } ?: throw IllegalStateException("File tak terbaca.")
                p.success(isi)
            }
        } catch (e: Throwable) {
            p.error("IO_FAILED", e.message ?: "Gagal mengakses file.", null)
        }
    }
}
