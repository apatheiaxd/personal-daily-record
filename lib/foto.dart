import 'package:flutter/services.dart';

/// Jembatan ke kamera dan galeri.
///
/// Sengaja memanggil **aplikasi kamera bawaan**, bukan membangun pratinjau
/// kamera sendiri di dalam aplikasi ini. Kamera bawaan sudah menangani fokus,
/// lampu kilat, orientasi, dan HDR — dan justru hal-hal itulah yang menentukan
/// apakah tulisan di papan tulis dari kursi belakang terbaca atau tidak.
/// Pratinjau seadanya akan terlihat lebih "terintegrasi" dan menghasilkan foto
/// yang lebih buruk, dan foto papan tulis yang tak terbaca sama saja dengan
/// tak memotret.
///
/// Konsekuensinya yang harus diterima: aplikasi berpindah ke depan sebentar.
/// Itu ditangani lewat penjaga [Kunci.dialogSistem] di pemanggilnya, sama
/// seperti pemilih nada dan sidik jari.
class Foto {
  static const _ch = MethodChannel('workspace/native');

  /// Buka kamera, simpan hasilnya ke [jalur].
  ///
  /// Mengembalikan jalur berkasnya, atau **null kalau dibatalkan** —
  /// membatalkan bukan galat, jadi ia tak melempar. Berkas kosong yang
  /// terlanjur dibuat ikut dibuang di sisi Android.
  static Future<String?> kamera(String jalur) async {
    try {
      return await _ch.invokeMethod<String>('fotoKamera', {'jalur': jalur});
    } on PlatformException catch (e) {
      throw e.message ?? 'Kamera tak bisa dibuka.';
    } catch (_) {
      throw 'Kamera tak tersedia di perangkat ini.';
    }
  }

  /// Pilih foto dari galeri, salin ke [folder]. Kembalikan jalur salinannya.
  ///
  /// Disalin, bukan disimpan sebagai URI: izin baca URI galeri hilang sesudah
  /// HP restart, dan foto yang menghilang sendiri adalah kegagalan yang
  /// mustahil ditebak pemakainya.
  static Future<List<String>> galeri(String folder) async {
    try {
      final r = await _ch
          .invokeMethod<List<Object?>>('fotoGaleri', {'folder': folder});
      return (r ?? const []).map((e) => e.toString()).toList();
    } on PlatformException catch (e) {
      throw e.message ?? 'Galeri tak bisa dibuka.';
    } catch (_) {
      throw 'Pemilih gambar tak tersedia di perangkat ini.';
    }
  }
}
