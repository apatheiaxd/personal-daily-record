import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'lokasi.dart' show kAlamatLokasi;

/// Sambungan ke server Daily Record: masuk sekali, salinan terakhir tiap
/// layar, dan antrean penulisan untuk saat tidak ada jaringan.
///
/// Servernya sumber utama dan rutenya sama dengan halaman web, jadi aturan
/// datanya tidak ditulis dua kali. Kontraknya: `KONTRAK-SINKRON.md`.

/// Alamat bawaan yang ditanam saat membangun APK. Kosong di source terbuka.
const kAlamatServer = kAlamatLokasi;

typedef Peta = Map<String, dynamic>;

/// Pembacaan jawaban server yang longgar: kolom yang tidak ada tidak pernah
/// menjatuhkan layarnya.
extension BacaPeta on Map<String, dynamic> {
  List<Peta> daftar(String k) => [
    for (final e in (this[k] as List?) ?? const [])
      if (e is Map) Peta.from(e),
  ];
  Peta? peta(String k) => this[k] is Map ? Peta.from(this[k] as Map) : null;
  String teks(String k) => this[k] == null ? '' : '${this[k]}';
  int? angka(String k) => (this[k] as num?)?.toInt();
  bool ya(String k) => this[k] == true || this[k] == 1;

  /// Ada isinya: bukan kosong, bukan nol, bukan false.
  bool ada(String k) => !const [null, false, 0, ''].contains(this[k]);
}

class GalatServer implements Exception {
  final String pesan;

  /// Kode jawaban; 0 = server tidak terjangkau.
  final int http;
  const GalatServer(this.pesan, this.http);

  /// Belum tentu ditolak: boleh dicoba lagi nanti.
  bool get sementara =>
      http == 0 || http == 401 || http == 409 || http == 429 || http >= 500;

  @override
  String toString() => pesan;
}

class KeadaanServer {
  final String alamat;
  final bool masuk;

  /// Sesi lama ditolak server, jadi harus masuk lagi.
  final bool habis;

  /// Penulisan yang belum sampai ke server.
  final int antre;

  /// Penulisan yang ditolak server beserta alasannya.
  final List<String> ditolak;

  const KeadaanServer({
    this.alamat = kAlamatServer,
    this.masuk = false,
    this.habis = false,
    this.antre = 0,
    this.ditolak = const [],
  });
}

/// Jawaban sebuah GET, dari server atau dari salinan terakhirnya.
typedef Bacaan = ({Peta data, DateTime? salinan});

class Server {
  static const _ch = MethodChannel('workspace/native');
  static final keadaan = ValueNotifier(const KeadaanServer());

  static String _alamat = kAlamatServer;
  static String? _sesi;
  static bool _habis = false;
  static List<Peta> _antre = [];
  static List<String> _ditolak = [];
  static Directory? _folder;

  @visibleForTesting
  static HttpClient Function() klien = HttpClient.new;

  static bool get masuk => _sesi != null;
  static String get alamat => _alamat;
  static int get jumlahAntre => _antre.length;

  static void _kabarkan() => keadaan.value = KeadaanServer(
    alamat: _alamat,
    masuk: masuk,
    habis: _habis,
    antre: _antre.length,
    ditolak: List.of(_ditolak),
  );

  // ── tempat penyimpanan ──────────────────────────────────────────────────

  /// Folder internal aplikasi, bukan `Data`: isinya salinan dari server dan
  /// tidak perlu terlihat lewat kabel.
  static Future<Directory> folder() async {
    final ada = _folder;
    if (ada != null) return ada;
    final d = Directory('${(await getApplicationSupportDirectory()).path}/server');
    await d.create(recursive: true);
    return _folder = d;
  }

  static Future<void> _tulisBerkas(File f, String isi) async {
    await f.parent.create(recursive: true);
    final t = File('${f.path}.tmp');
    await t.writeAsString(isi, flush: true);
    await t.rename(f.path);
  }

  static Future<void> muat() async {
    try {
      final s = await _ch.invokeMethod<String>('rahasiaBaca', {'nama': 'sesi'});
      if (s != null) {
        final j = Peta.from(jsonDecode(s) as Map);
        if (j.teks('alamat').isNotEmpty) _alamat = j.teks('alamat');
        _sesi = j['sesi'] as String?;
      }
    } catch (_) {}
    try {
      final f = File('${(await folder()).path}/antrean.json');
      if (await f.exists()) {
        final j = Peta.from(jsonDecode(await f.readAsString()) as Map);
        _antre = j.daftar('antre');
        _ditolak = [...((j['ditolak'] as List?) ?? const []).map((e) => '$e')];
      }
    } catch (_) {}
    await Ingatan.muat();
    _kabarkan();
  }

  static Future<void> _simpanAntre() async {
    _kabarkan();
    await _tulisBerkas(
      File('${(await folder()).path}/antrean.json'),
      jsonEncode({'antre': _antre, 'ditolak': _ditolak}),
    );
  }

  static Future<void> _simpanSesi() async {
    try {
      await _ch.invokeMethod<Object?>('rahasiaSimpan', {
        'nama': 'sesi',
        'isi': _sesi == null ? '' : jsonEncode({'alamat': _alamat, 'sesi': _sesi}),
      });
    } on MissingPluginException {
      // Di luar Android tidak ada tempat rahasianya; sesi tinggal di memori.
    } on PlatformException {
      throw const GalatServer('Sesinya tidak bisa disimpan di HP ini.', 0);
    }
  }

  @visibleForTesting
  static Future<void> pasang(String alamat, String? sesi) async {
    _alamat = alamat;
    _sesi = sesi;
    _habis = false;
    _antre = [];
    _ditolak = [];
    _folder = null;
    _mengirim = null;
    Ingatan.lupakan();
    _kabarkan();
  }

  // ── masuk dan keluar ────────────────────────────────────────────────────

  static String _nomor(String s) {
    final n = s.replaceAll(RegExp(r'[^\d+]'), '');
    if (n.length < 9) throw const GalatServer('Nomor WhatsApp-nya belum lengkap.', 422);
    return n;
  }

  static Future<void> mintaKode(String alamat, String nomor) async {
    await _panggil('POST', '$alamat/api/masuk/minta', {'nomor': _nomor(nomor)}, sesi: false);
  }

  static Future<void> periksaKode(String alamat, String nomor, String kode) async {
    final k = kode.replaceAll(RegExp(r'\D'), '');
    if (k.length != 6) throw const GalatServer('Kodenya 6 angka.', 422);
    final j = await _panggil(
      'POST',
      '$alamat/api/masuk/periksa',
      {'nomor': _nomor(nomor), 'kode': k},
      sesi: false,
    );
    final s = j.kue;
    if (s == null || s.isEmpty) {
      throw const GalatServer('Jawaban server tidak dikenali.', 500);
    }
    if (alamat != _alamat) await buangSalinan();
    _alamat = alamat;
    _sesi = s;
    _habis = false;
    await _simpanSesi();
    _kabarkan();
    unawaited(kirimAntre().then((_) {}, onError: (_) {}));
  }

  /// Keluar atas kemauan sendiri. Salinan layar ikut dibuang; blok di HP
  /// tidak disentuh.
  static Future<void> keluar() async {
    try {
      await kirim('POST', 'masuk/keluar', const {});
    } catch (_) {}
    _sesi = null;
    _habis = false;
    _antre = [];
    _ditolak = [];
    await _simpanSesi();
    await _simpanAntre();
    await buangSalinan();
    await Ingatan.buangDraf();
  }

  // ── permintaan ──────────────────────────────────────────────────────────

  static Future<({int kode, Peta isi, String? kue})> _panggil(
    String metode,
    String url,
    Object? badan, {
    String? kunci,
    bool sesi = true,
    List<int>? mentah,
    File? berkas,
    void Function(int)? maju,
  }) async {
    final h = klien()..connectionTimeout = const Duration(seconds: 12);
    try {
      final r = await h.openUrl(metode, Uri.parse(url));
      _kepala(r, sesi: sesi, kunci: kunci, tulis: metode != 'GET');
      if (mentah != null) {
        r.headers.contentType = ContentType('application', 'octet-stream');
        r.add(mentah);
      } else if (berkas != null) {
        // Dialirkan, tidak pernah utuh di memori.
        r.headers.contentType = ContentType('application', 'json');
        r.contentLength = await berkas.length();
        var n = 0;
        await r
            .addStream(
              berkas.openRead().map((b) {
                maju?.call(n += b.length);
                return b;
              }),
            )
            .timeout(const Duration(minutes: 5));
      } else if (badan != null) {
        r.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
        r.add(utf8.encode(jsonEncode(badan)));
      }
      final j = await r.close().timeout(Duration(seconds: berkas == null ? 45 : 300));
      final teks = await utf8.decodeStream(j).timeout(const Duration(seconds: 45));
      Peta isi = {};
      try {
        final d = jsonDecode(teks);
        if (d is Map) isi = Peta.from(d);
      } catch (_) {}
      if (j.statusCode < 200 || j.statusCode >= 300) {
        if (j.statusCode == 401 && sesi) await _sesiHabis();
        final p = isi.teks('pesan');
        throw GalatServer(
          p.isNotEmpty ? p : 'Server menolak (kode ${j.statusCode}).',
          j.statusCode,
        );
      }
      return (
        kode: j.statusCode,
        isi: isi,
        kue: j.cookies.where((c) => c.name == 'dr').firstOrNull?.value,
      );
    } on GalatServer {
      rethrow;
    } catch (_) {
      throw const GalatServer('Tidak tersambung ke server.', 0);
    } finally {
      h.close(force: true);
    }
  }

  static void _kepala(
    HttpClientRequest r, {
    bool sesi = true,
    String? kunci,
    bool tulis = false,
  }) {
    r.followRedirects = false;
    r.headers
      ..set(HttpHeaders.userAgentHeader, 'PersonalDailyRecord (Android)')
      ..set('X-Zona', '${DateTime.now().timeZoneOffset.inMinutes}');
    if (tulis) r.headers.set('X-Daily-Record', '1');
    if (kunci != null) r.headers.set('X-Kunci', kunci);
    if (sesi) {
      final s = _sesi;
      if (s == null) throw const GalatServer('Masuk dulu.', 401);
      r.headers.set(HttpHeaders.authorizationHeader, 'Bearer $s');
    }
  }

  /// Antreannya sengaja tidak dibuang: dikirim lagi sesudah masuk ulang.
  static Future<void> _sesiHabis() async {
    if (_sesi == null) return;
    _sesi = null;
    _habis = true;
    _kabarkan();
    try {
      await _simpanSesi();
    } catch (_) {}
  }

  /// Satu permintaan yang jawabannya dibutuhkan sekarang juga.
  static Future<Peta> kirim(
    String metode,
    String jalur, [
    Object? badan,
    String? kunci,
  ]) async => (await _panggil(metode, '$_alamat/api/$jalur', badan, kunci: kunci)).isi;

  static Future<Peta> kirimMentah(String jalur, List<int> isi) async =>
      (await _panggil('POST', '$_alamat/api/$jalur', null, mentah: isi)).isi;

  /// Kirim isi satu berkas sebagai aliran. [maju] = jumlah byte yang terkirim.
  static Future<Peta> kirimBerkas(String jalur, File f, {void Function(int)? maju}) async =>
      (await _panggil('POST', '$_alamat/api/$jalur', null, berkas: f, maju: maju)).isi;

  /// Unduh jawaban [jalur] ke [f] dari awal.
  static Future<void> unduhKe(String jalur, File f, {void Function(int)? maju}) async {
    if (await f.exists()) await f.delete();
    await _unduh(jalur, f, maju: (n, _) => maju?.call(n));
  }

  /// Unduh isi satu berkas ke [paruh], disambung bila sudah ada sebagiannya.
  /// Mengembalikan nama berkasnya menurut server.
  static Future<String> unduh(
    int id,
    File paruh, {
    void Function(int masuk, int dari)? maju,
  }) => _unduh('berkas/$id', paruh, maju: maju);

  static Future<String> _unduh(
    String jalur,
    File paruh, {
    void Function(int masuk, int dari)? maju,
  }) async {
    final h = klien()..connectionTimeout = const Duration(seconds: 12);
    IOSink? keluar;
    try {
      final ada = await paruh.exists() ? await paruh.length() : 0;
      final r = await h.getUrl(Uri.parse('$_alamat/api/$jalur'));
      _kepala(r);
      if (ada > 0) r.headers.set(HttpHeaders.rangeHeader, 'bytes=$ada-');
      final j = await r.close().timeout(const Duration(seconds: 45));
      final k = j.statusCode;
      if (k == 416) {
        await j.drain<void>();
        await paruh.delete();
        throw const GalatServer('Unduhannya diulang dari awal.', 0);
      }
      if (k != 200 && k != 206) {
        await j.drain<void>();
        if (k == 401) await _sesiHabis();
        throw GalatServer('Berkasnya tidak bisa diambil (kode $k).', k);
      }
      final sambung = k == 206;
      var masuk = sambung ? ada : 0;
      final dari = masuk + (j.contentLength < 0 ? 0 : j.contentLength);
      await paruh.parent.create(recursive: true);
      keluar = paruh.openWrite(mode: sambung ? FileMode.append : FileMode.write);
      await for (final b in j.timeout(const Duration(seconds: 60))) {
        keluar.add(b);
        masuk += b.length;
        maju?.call(masuk, dari);
      }
      await keluar.flush();
      if (j.contentLength >= 0 && masuk != dari) {
        throw const GalatServer('Tidak tersambung ke server.', 0);
      }
      final n = RegExp(r"filename\*=UTF-8''([^;]+)")
          .firstMatch(j.headers.value('content-disposition') ?? '')
          ?.group(1);
      return n == null ? '' : Uri.decodeComponent(n);
    } on GalatServer {
      rethrow;
    } on FileSystemException {
      throw const GalatServer('Berkasnya tidak bisa disimpan. Cek ruang HP.', 422);
    } catch (_) {
      throw const GalatServer('Tidak tersambung ke server.', 0);
    } finally {
      try {
        await keluar?.close();
      } catch (_) {}
      h.close(force: true);
    }
  }

  // ── membaca, dengan salinan ─────────────────────────────────────────────

  static Future<File> _salinan(String jalur) async => File(
    '${(await folder()).path}/salinan/'
    '${jalur.replaceAll(RegExp(r'[^A-Za-z0-9=-]'), '_')}.json',
  );

  /// Dipakai juga sesudah riwayat lokasi dihapus: salinannya memuat titik.
  static Future<void> buangSalinan() async {
    try {
      final d = Directory('${(await folder()).path}/salinan');
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }

  static Future<Bacaan?> bacaSalinan(String jalur) async {
    try {
      final f = await _salinan(jalur);
      if (!await f.exists()) return null;
      return (
        data: Peta.from(jsonDecode(await f.readAsString()) as Map),
        salinan: await f.lastModified(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> simpanSalinan(String jalur, Peta data) async {
    try {
      await _tulisBerkas(await _salinan(jalur), jsonEncode(data));
    } catch (_) {}
  }

  /// Baca dari server; kalau tidak terjangkau, pakai salinan terakhir.
  static Future<Bacaan> ambil(String jalur) async {
    // Yang ditulis di HP harus sampai lebih dulu, kalau tidak layarnya
    // menampilkan keadaan sebelum perubahan itu.
    if (_antre.isNotEmpty) await kirimAntre();
    try {
      final d = await kirim('GET', jalur);
      unawaited(simpanSalinan(jalur, d));
      return (data: d, salinan: null);
    } on GalatServer catch (e) {
      if (e.http != 0 && e.http < 500) rethrow;
      final s = await bacaSalinan(jalur);
      if (s == null) rethrow;
      return s;
    }
  }

  // ── menulis, dengan antrean ─────────────────────────────────────────────

  static String kunciBaru() {
    final r = Random.secure();
    return [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Kirim satu penulisan. Jawabannya dikembalikan; null = masuk antrean dan
  /// dikirim saat tersambung. Yang ditolak server dilempar sebagai galat.
  static Future<Peta?> tulis(String metode, String jalur, [Object? badan]) async {
    final kunci = metode == 'POST' ? kunciBaru() : null;
    if (_antre.isNotEmpty) await kirimAntre();
    if (_antre.isEmpty) {
      try {
        return await kirim(metode, jalur, badan, kunci);
      } on GalatServer catch (e) {
        if (metode == 'DELETE' && e.http == 404) return {};
        if (!e.sementara) rethrow;
      }
    }
    _antre.add({'metode': metode, 'jalur': jalur, 'badan': badan, 'kunci': kunci, 'coba': 0});
    await _simpanAntre();
    return null;
  }

  static Future<bool>? _mengirim;

  /// Kirim antrean berurutan. true = habis.
  static Future<bool> kirimAntre() =>
      _mengirim ??= _kirimAntre().whenComplete(() => _mengirim = null);

  static Future<bool> _kirimAntre() async {
    while (_antre.isNotEmpty && masuk) {
      final x = _antre.first;
      try {
        await kirim(x.teks('metode'), x.teks('jalur'), x['badan'], x['kunci'] as String?);
      } on GalatServer catch (e) {
        final sudah = x['metode'] == 'DELETE' && e.http == 404;
        // Bentrok yang tidak kunjung reda tidak boleh menahan yang di
        // belakangnya selamanya.
        x['coba'] = (x.angka('coba') ?? 0) + (e.http == 409 ? 1 : 0);
        if (e.sementara && x.angka('coba')! < 5) {
          await _simpanAntre();
          return false;
        }
        if (!sudah) _ditolak = [..._ditolak, e.pesan].reversed.take(10).toList().reversed.toList();
      }
      if (_antre.isEmpty || !identical(_antre.first, x)) break;
      _antre.removeAt(0);
      await _simpanAntre();
    }
    return _antre.isEmpty;
  }

  static Future<void> lupakanDitolak() async {
    _ditolak = [];
    await _simpanAntre();
  }
}

/// Pilihan kecil milik HP ini dan draf yang belum terkirim.
class Ingatan {
  static Peta _isi = {};

  static Future<File> _f() async => File('${(await Server.folder()).path}/ingatan.json');

  static Future<void> muat() async {
    try {
      final f = await _f();
      if (await f.exists()) _isi = Peta.from(jsonDecode(await f.readAsString()) as Map);
    } catch (_) {}
  }

  @visibleForTesting
  static void lupakan() => _isi = {};

  static String? baca(String k) => _isi[k] as String?;

  static Future<void> _antre = Future.value();

  static Future<void> tulis(String k, String? v) {
    if (v == null) {
      _isi.remove(k);
    } else {
      _isi[k] = v;
    }
    final isi = jsonEncode(_isi);
    return _antre = _antre.then((_) async {
      try {
        await Server._tulisBerkas(await _f(), isi);
      } catch (_) {}
    });
  }

  static Future<void> buangDraf() async {
    _isi.removeWhere((k, _) => k.startsWith('draf.'));
    await tulis('draf.', null);
  }
}
