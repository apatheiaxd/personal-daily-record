import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Rekam lokasi: jembatan ke perekamnya (Kotlin) dan penyambungan HP.
///
/// Perekaman dan pengirimannya hidup di `LokasiService.kt`, karena harus jalan
/// saat aplikasinya ditutup. Di sini hanya yang butuh layar: menyambungkan HP
/// ke server lewat kode WhatsApp, membaca keadaan, dan mengubah setelan.
///
/// Kontrak lengkapnya: `KONTRAK-LOKASI.md`.

/// Alamat server bawaan, ditanam saat membangun APK:
/// `--dart-define=ALAMAT_LOKASI=https://...`. Kosong di source terbuka, jadi
/// pemakainya mengisi alamat servernya sendiri.
const kAlamatLokasi = String.fromEnvironment('ALAMAT_LOKASI');

/// Selang rekam yang diterima server, menit.
const kSelangLokasi = [1, 2, 5, 15];

class GalatLokasi implements Exception {
  final String pesan;
  const GalatLokasi(this.pesan);

  @override
  String toString() => pesan;
}

/// Keadaan perekam di HP ini.
class KeadaanLokasi {
  final bool tersambung;

  /// Server memutus HP ini (dicabut lewat web).
  final bool dicabut;
  final bool jalan;
  final bool jeda;
  final int selang;

  /// Ada perubahan setelan dari HP yang belum sampai ke server.
  final bool tunda;

  /// Titik yang belum terkirim.
  final int antre;
  final int titikTerakhir;
  final int kirimTerakhir;

  /// Kode jawaban server terakhir; 0 = tidak tersambung.
  final int kode;
  final bool izin;
  final bool izinSelalu;
  final bool lokasiHidup;
  final bool baterai;
  final String namaHp;

  const KeadaanLokasi({
    this.tersambung = false,
    this.dicabut = false,
    this.jalan = false,
    this.jeda = false,
    this.selang = 2,
    this.tunda = false,
    this.antre = 0,
    this.titikTerakhir = 0,
    this.kirimTerakhir = 0,
    this.kode = 200,
    this.izin = false,
    this.izinSelalu = false,
    this.lokasiHidup = true,
    this.baterai = false,
    this.namaHp = 'HP',
  });

  factory KeadaanLokasi.dari(Map<Object?, Object?> m) {
    int angka(String k, [int b = 0]) => (m[k] as num?)?.toInt() ?? b;
    return KeadaanLokasi(
      tersambung: m['tersambung'] == true,
      dicabut: m['dicabut'] == true,
      jalan: m['jalan'] == true,
      jeda: m['jeda'] == true,
      selang: angka('selang', 2),
      tunda: m['tunda'] == true,
      antre: angka('antre'),
      titikTerakhir: angka('titikTerakhir'),
      kirimTerakhir: angka('kirimTerakhir'),
      kode: angka('kode', 200),
      izin: m['izin'] == true,
      izinSelalu: m['izinSelalu'] == true,
      lokasiHidup: m['lokasiHidup'] != false,
      baterai: m['baterai'] == true,
      namaHp: (m['namaHp'] as String?) ?? 'HP',
    );
  }

  /// Yang menghalangi perekaman sekarang, atau null.
  String? get halangan {
    if (!tersambung || jeda) return null;
    if (!izin) return 'Izin lokasi belum diberikan.';
    if (!lokasiHidup) return 'Lokasi HP sedang mati.';
    if (!izinSelalu) {
      return 'Izinnya baru saat aplikasi dibuka. Pilih "Izinkan sepanjang '
          'waktu" supaya tetap merekam sesudah HP dinyalakan ulang.';
    }
    return null;
  }

  String get ringkas {
    if (!tersambung) {
      return dicabut ? 'HP ini diputus dari server.' : 'Belum disambungkan.';
    }
    if (jeda) return 'Dijeda.';
    if (halangan != null) return halangan!;
    return jalan ? 'Merekam tiap $selang menit.' : 'Belum berjalan.';
  }
}

/// Rapikan alamat server yang diketik. Hanya https: token tidak boleh lewat
/// jaringan tanpa sandi.
String rapikanAlamat(String s) {
  var t = s.trim().replaceAll(RegExp(r'/+$'), '');
  if (t.isEmpty) throw const GalatLokasi('Alamat servernya belum diisi.');
  if (!t.contains('://')) t = 'https://$t';
  final u = Uri.tryParse(t);
  if (u == null || u.scheme != 'https' || u.host.isEmpty) {
    throw const GalatLokasi('Alamat servernya harus diawali https://');
  }
  return t;
}

class Lokasi {
  static const _ch = MethodChannel('workspace/native');

  static Future<KeadaanLokasi> _panggil(String m, [Map<String, Object?>? a]) async {
    try {
      final h = await _ch.invokeMethod<Map<Object?, Object?>>(m, a);
      return h == null ? const KeadaanLokasi() : KeadaanLokasi.dari(h);
    } on PlatformException catch (e) {
      throw GalatLokasi(e.message ?? 'Perekam lokasi tidak menjawab.');
    } on MissingPluginException {
      return const KeadaanLokasi();
    }
  }

  static Future<KeadaanLokasi> keadaan() => _panggil('lokasiKeadaan');
  static Future<KeadaanLokasi> segarkan() => _panggil('lokasiSegarkan');
  static Future<KeadaanLokasi> putus() => _panggil('lokasiPutus');

  static Future<KeadaanLokasi> setel({bool? jeda, int? selang}) =>
      _panggil('lokasiSetel', {'jeda': ?jeda, 'selang': ?selang});

  static Future<KeadaanLokasi> sambung(String alamat, String token) =>
      _panggil('lokasiSambung', {'alamat': alamat, 'token': token});

  static Future<void> buka(String metode) async {
    try {
      await _ch.invokeMethod<Object?>(metode);
    } catch (_) {}
  }
}

/// Menyambungkan HP: minta kode WhatsApp, tukar jadi token perangkat, lalu
/// keluar dari sesinya. Yang tersisa di HP hanya token, yang cuma bisa
/// mengirim titik dan mengubah jeda serta selang.
class SambungLokasi {
  final String alamat;
  final HttpClient Function() _klien;

  SambungLokasi(this.alamat, {HttpClient Function()? klien})
    : _klien = klien ?? HttpClient.new;

  Future<void> mintaKode(String nomor) async {
    final n = nomor.replaceAll(RegExp(r'[^\d+]'), '');
    if (n.length < 9) throw const GalatLokasi('Nomor WhatsApp-nya belum lengkap.');
    await _kirim('/api/masuk/minta', {'nomor': n}, boleh: {202, 200});
  }

  /// Mengembalikan token perangkat.
  Future<String> tukar(String nomor, String kode, String namaHp) async {
    final n = nomor.replaceAll(RegExp(r'[^\d+]'), '');
    final k = kode.replaceAll(RegExp(r'\D'), '');
    if (k.length != 6) throw const GalatLokasi('Kodenya 6 angka.');
    final masuk = await _kirim('/api/masuk/periksa', {'nomor': n, 'kode': k});
    final sesi = masuk.sesi;
    if (sesi == null) {
      throw const GalatLokasi('Jawaban server tidak dikenali.');
    }
    try {
      final p = await _kirim('/api/perangkat', {'nama': namaHp}, sesi: sesi);
      final token = p.isi['token'];
      if (token is! String || token.isEmpty) {
        throw const GalatLokasi('Jawaban server tidak dikenali.');
      }
      return token;
    } finally {
      // Sesinya bisa membuka seluruh catatan, jadi dibuang apa pun hasilnya.
      try {
        await _kirim('/api/masuk/keluar', const {}, sesi: sesi, boleh: {204, 200});
      } catch (_) {}
    }
  }

  Future<({Map<String, dynamic> isi, String? sesi})> _kirim(
    String jalur,
    Map<String, Object?> badan, {
    String? sesi,
    Set<int> boleh = const {200},
  }) async {
    final h = _klien()..connectionTimeout = const Duration(seconds: 15);
    try {
      final r = await h.postUrl(Uri.parse('$alamat$jalur'));
      r.followRedirects = false;
      r.headers
        ..set('X-Daily-Record', '1')
        ..set(HttpHeaders.userAgentHeader, 'PersonalDailyRecord (Android)')
        ..contentType = ContentType('application', 'json', charset: 'utf-8');
      if (sesi != null) r.headers.set(HttpHeaders.cookieHeader, 'dr=$sesi');
      r.add(utf8.encode(jsonEncode(badan)));
      final j = await r.close().timeout(const Duration(seconds: 25));
      final teks = await utf8.decodeStream(j).timeout(const Duration(seconds: 25));
      Map<String, dynamic> isi = const {};
      try {
        final d = jsonDecode(teks);
        if (d is Map<String, dynamic>) isi = d;
      } catch (_) {}
      if (!boleh.contains(j.statusCode)) {
        final p = isi['pesan'];
        throw GalatLokasi(
          p is String && p.isNotEmpty
              ? p
              : 'Server menolak (kode ${j.statusCode}).',
        );
      }
      return (
        isi: isi,
        sesi: j.cookies.where((c) => c.name == 'dr').firstOrNull?.value,
      );
    } on GalatLokasi {
      rethrow;
    } on TimeoutException {
      throw const GalatLokasi('Server terlalu lama menjawab. Coba lagi.');
    } catch (_) {
      throw const GalatLokasi('Server tidak bisa dihubungi. Periksa internet.');
    } finally {
      h.close(force: true);
    }
  }
}
