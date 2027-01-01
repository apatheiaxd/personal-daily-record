import 'dart:convert';

import 'package:flutter/services.dart';

/// Pembaruan aplikasi lewat server tempat HP ini masuk: cukup sesi web atau
/// sambungan rekam lokasi, salah satu.
///
/// Urutannya tetap: unduh, cocokkan sidik jari berkasnya, cadangkan catatan,
/// baru serahkan ke pemasang Android. Pemiliknya yang menekan Pasang, dan
/// Android sendiri menolak APK dengan tanda tangan lain.

class GalatPembaruan implements Exception {
  final String pesan;
  const GalatPembaruan(this.pesan);

  @override
  String toString() => pesan;
}

class Rilis {
  final String versi;
  final int kode;
  final String unduh;
  final String sha256;
  final int ukuran;
  final String catatan;

  const Rilis({
    required this.versi,
    required this.kode,
    required this.unduh,
    required this.sha256,
    required this.ukuran,
    this.catatan = '',
  });

  /// null = server belum punya rilis (semua kolomnya null).
  static Rilis? dari(String badan) {
    try {
      final j = jsonDecode(badan) as Map<String, dynamic>;
      if (j['versi'] == null || j['versi_kode'] == null) return null;
      return Rilis(
        versi: j['versi'] as String,
        kode: (j['versi_kode'] as num).toInt(),
        unduh: j['unduh'] as String,
        sha256: j['sha256'] as String,
        ukuran: (j['ukuran'] as num).toInt(),
        catatan: (j['catatan'] as String?) ?? '',
      );
    } catch (_) {
      throw const GalatPembaruan('Jawaban server tidak dikenali.');
    }
  }
}

class Pembaruan {
  static const _ch = MethodChannel('workspace/native');

  /// Diganti uji.
  static DateTime Function() jam = DateTime.now;

  /// Rilis yang lebih baru daripada yang terpasang, atau null.
  static Future<Rilis?> cek() async {
    final Map<Object?, Object?>? m;
    try {
      m = await _ch.invokeMethod<Map<Object?, Object?>>('pembaruanCek');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      throw const GalatPembaruan(
        'Server tidak bisa dihubungi. Periksa internet.',
      );
    }
    final kode = (m?['kode'] as num?)?.toInt() ?? 0;
    if (kode == 401) {
      throw const GalatPembaruan(
        'HP ini belum masuk ke servermu. Buka halaman web di sidebar, misalnya '
        'Hari ini, lalu masuk.',
      );
    }
    if (kode != 200) throw GalatPembaruan('Server menolak (kode $kode).');
    final r = Rilis.dari((m?['badan'] as String?) ?? '');
    final terpasang = (m?['terpasang'] as num?)?.toInt() ?? 0;
    return r != null && r.kode > terpasang ? r : null;
  }

  /// Unduh dan periksa. Mengembalikan jalur APK di folder sementara.
  static Future<String> unduh(Rilis r) async {
    try {
      final j = await _ch.invokeMethod<String>('pembaruanUnduh', {
        'jalur': r.unduh,
        'sha256': r.sha256,
        'ukuran': r.ukuran,
      });
      return j!;
    } on PlatformException catch (e) {
      throw GalatPembaruan('Unduhannya gagal: ${e.message}.');
    }
  }

  static Future<int> terunduh() async {
    try {
      return await _ch.invokeMethod<int>('pembaruanMaju') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Simpan cadangan di luar folder aplikasi. Melempar kalau gagal: tanpa
  /// cadangan, pemasangannya tidak dilanjutkan.
  static Future<void> cadangkan(String nama, String isi) async {
    try {
      final otomatis = await _ch.invokeMethod<bool>('pembaruanCadangkan', {
        'nama': nama,
        'isi': isi,
      });
      if (otomatis == true) return;
      // Android 9 ke bawah: tempatnya dipilih pemiliknya.
      if (await _ch.invokeMethod<bool>('saveJson', {
            'nama': nama,
            'isi': isi,
          }) ==
          true) {
        return;
      }
    } on PlatformException catch (_) {}
    throw const GalatPembaruan(
      'Cadangan catatannya gagal dibuat, jadi pembaruannya tidak dilanjutkan.',
    );
  }

  /// false = Android meminta izin memasang dulu.
  static Future<bool> pasang(String jalur) async {
    try {
      return await _ch.invokeMethod<bool>('pembaruanPasang', {
            'jalur': jalur,
          }) ??
          false;
    } on PlatformException {
      throw const GalatPembaruan('Pemasang Android tidak bisa dibuka.');
    }
  }
}
