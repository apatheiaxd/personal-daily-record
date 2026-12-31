import 'dart:async';

import 'package:flutter/services.dart';

/// Jembatan ke perekam & pemutar suara di sisi Android.
///
/// Sengaja tipis: seluruh logikanya ada di Kotlin ([Perekam], [RekamService]),
/// dan lapisan ini cuma memberi nama yang enak dibaca serta menyeragamkan
/// kegagalan jadi String yang bisa langsung ditampilkan.
///
/// **Semua metodenya aman dipanggil tanpa sisi native** — di uji widget, tak
/// ada Android sama sekali, dan melempar di situ akan membuat seluruh layar
/// Catatan tak bisa diuji.
class Rekam {
  static const _ch = MethodChannel('workspace/native');

  /// Nama berkas untuk rekaman baru: `<nama blok> - YYYY-MM-DD HH.mm.ss`.
  ///
  /// Titik, bukan titik dua, di bagian jamnya. `:` dilarang di nama berkas
  /// pada FAT32/exFAT — format kartu SD dan penyimpanan bersama Android — dan
  /// kegagalannya muncul sebagai rekaman yang tak bisa dibuat, bukan sebagai
  /// nama yang dirapikan sendiri.
  static String namaBaru(String namaBlok, DateTime saat) =>
      '${bersih(namaBlok)} - ${capWaktu(saat)}';

  /// Cap waktu untuk nama berkas: `2026-08-23 09.05.07`.
  ///
  /// Ini yang dipakai sejak 3.6.0 — nama bloknya sudah jadi nama foldernya,
  /// jadi mengulanginya di tiap berkas cuma memanjangkan nama tanpa menambah
  /// informasi.
  ///
  /// Titik, bukan titik dua, di bagian jamnya. `:` dilarang di nama berkas
  /// pada FAT32/exFAT — format kartu SD dan penyimpanan bersama Android — dan
  /// kegagalannya muncul sebagai rekaman yang tak bisa DIBUAT.
  static String capWaktu(DateTime saat) {
    final d = saat;
    String p(int n, [int l = 2]) => n.toString().padLeft(l, '0');
    final tgl = '${p(d.year, 4)}-${p(d.month)}-${p(d.day)}';
    final jam = '${p(d.hour)}.${p(d.minute)}.${p(d.second)}';
    return '$tgl $jam';
  }

  /// Bersihkan teks supaya aman jadi nama berkas ATAU nama folder.
  ///
  /// Yang dibuang cuma yang benar-benar dilarang. Spasi dan huruf besar
  /// dibiarkan: folder ini akan dibuka manusia lewat file manager, dan
  /// "Kalkulus Lanjut" jauh lebih berguna daripada "kalkulus_lanjut".
  static String bersih(String s) {
    final t = s
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Titik di ujung membuat Windows menolak folder saat cadangan disalin ke
    // komputer, dan namanya diam-diam berubah.
    final u = t.replaceAll(RegExp(r'\.+$'), '').trim();
    return u.isEmpty ? 'Tanpa nama' : u;
  }

  // ── merekam ─────────────────────────────────────────────────────────────

  /// Minta izin mikrofon. `true` kalau SUDAH diberikan sebelum ini.
  ///
  /// Yang `false` belum tentu ditolak — bisa jadi dialognya baru saja muncul
  /// dan jawabannya belum ada. Pemanggil harus memperlakukannya sebagai
  /// "coba lagi", bukan sebagai penolakan.
  static Future<bool> izin() async {
    try {
      return await _ch.invokeMethod<bool>('rekamIzin') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Apakah aplikasi sudah dibebaskan dari penghemat baterai?
  ///
  /// Diperiksa SEBELUM merekam, bukan sesudah gagal. Rekaman panjang yang
  /// terputus baru ketahuan berjam-jam kemudian, saat kuliahnya sudah lewat
  /// dan tak bisa diulang — jadi satu-satunya waktu yang berguna untuk
  /// memperingatkan adalah sebelum tombolnya ditekan.
  ///
  /// `true` kalau sudah bebas ATAU kalau tak bisa diperiksa. Menganggap "tak
  /// tahu" sebagai "belum" berarti memperingatkan orang di perangkat yang
  /// baik-baik saja, dan peringatan yang sering salah akan diabaikan justru
  /// saat ia benar.
  static Future<bool> bebasBaterai() async {
    try {
      final m = await _ch.invokeMethod<Map<Object?, Object?>>('izinKeadaan');
      if (m == null) return true;
      return m['baterai'] != false;
    } catch (_) {
      return true;
    }
  }

  /// Mulai merekam ke [jalur]. Melempar String kalau gagal.
  static Future<void> mulai(String jalur, {String nama = ''}) async {
    try {
      await _ch.invokeMethod('rekamMulai', {'jalur': jalur, 'nama': nama});
    } on PlatformException catch (e) {
      throw e.message ?? 'Gagal mulai merekam.';
    } catch (_) {
      throw 'Perekam tak tersedia di perangkat ini.';
    }
  }

  /// Hentikan rekaman, kembalikan durasinya dalam milidetik.
  ///
  /// Layanan berhentinya ASINKRON, jadi durasinya tak bisa dijawab seketika —
  /// ia ditunggu di sini sampai layanan benar-benar berhenti. Batasnya 3 detik
  /// supaya tak menggantung selamanya kalau layanannya mati tak wajar;
  /// rekamannya sendiri tetap tersimpan, cuma durasinya jadi 0.
  static Future<int> berhenti() async {
    try {
      await _ch.invokeMethod('rekamBerhenti');
      for (var i = 0; i < 30; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!await jalan()) break;
      }
      return await _ch.invokeMethod<int>('rekamDurasi') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> batal() async {
    try {
      await _ch.invokeMethod('rekamBatal');
    } catch (_) {}
  }

  static Future<bool> jalan() async {
    try {
      return await _ch.invokeMethod<bool>('rekamJalan') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Galat rekaman terakhir dari sisi layanan, atau null.
  ///
  /// Ada karena layanan berjalan di luar panggilan MethodChannel: kalau
  /// mikrofon ditolak perangkat, kegagalannya terjadi SESUDAH `mulai()`
  /// menjawab sukses, dan tanpa jalan ini layar cuma menampilkan perekam yang
  /// tampak jalan padahal tak ada yang terekam.
  static Future<String?> galat() async {
    try {
      return await _ch.invokeMethod<String>('rekamGalat');
    } catch (_) {
      return null;
    }
  }

  /// Kenyaringan sesaat 0..1, untuk menggambar denyut saat merekam.
  static Future<double> nyaring() async {
    try {
      return await _ch.invokeMethod<double>('rekamNyaring') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  // ── memutar ─────────────────────────────────────────────────────────────

  /// Putar dari awal. Kembalikan durasi berkas dalam milidetik.
  static Future<int> mainkan(String jalur) async {
    try {
      return await _ch.invokeMethod<int>('mainMulai', {'jalur': jalur}) ?? 0;
    } on PlatformException catch (e) {
      throw e.message ?? 'Rekaman tak bisa diputar.';
    } catch (_) {
      throw 'Pemutar tak tersedia di perangkat ini.';
    }
  }

  static Future<void> jeda() async {
    try {
      await _ch.invokeMethod('mainJeda');
    } catch (_) {}
  }

  static Future<void> lanjut() async {
    try {
      await _ch.invokeMethod('mainLanjut');
    } catch (_) {}
  }

  static Future<void> lompat(int ms) async {
    try {
      await _ch.invokeMethod('mainLompat', {'ms': ms});
    } catch (_) {}
  }

  static Future<void> henti() async {
    try {
      await _ch.invokeMethod('mainHenti');
    } catch (_) {}
  }

  /// (posisi milidetik, sedang berbunyi?)
  static Future<(int, bool)> keadaan() async {
    try {
      final m = await _ch.invokeMethod<Map<Object?, Object?>>('mainKeadaan');
      if (m == null) return (0, false);
      return ((m['posisi'] as num?)?.toInt() ?? 0, m['main'] == true);
    } catch (_) {
      return (0, false);
    }
  }

  // ── berkas ──────────────────────────────────────────────────────────────

  static Future<bool> hapusBerkas(String jalur) async {
    try {
      return await _ch.invokeMethod<bool>('berkasHapus', {'jalur': jalur}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Pindahkan folder rekaman saat nama blok berubah.
  static Future<bool> pindahBerkas(String dari, String ke) async {
    try {
      return await _ch
              .invokeMethod<bool>('berkasPindah', {'dari': dari, 'ke': ke}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
