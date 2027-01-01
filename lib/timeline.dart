import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'kunci.dart';
import 'server.dart';

/// Timeline.json, bentuk ekspor Google Maps: dikirim ke server dan diambil
/// darinya. Berkasnya puluhan MB, jadi selalu dialirkan.
///
/// Isinya riwayat lokasi. Salinan sementaranya dihapus begitu selesai, juga
/// yang tertinggal dari percobaan yang terputus.
class Timeline {
  static const _ch = MethodChannel('workspace/native');
  static const _jalur = 'lokasi/timeline';

  static Future<Directory> _folder() async =>
      Directory('${(await getTemporaryDirectory()).path}/timeline');

  static Future<void> _bersihkan() async {
    try {
      final d = await _folder();
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }

  /// Null = tidak jadi memilih. [maju] = bagian yang sudah terkirim, 0 sampai 1.
  static Future<({int kunjungan, int perjalanan})?> impor({void Function(double)? maju}) async {
    await _bersihkan();
    try {
      final p = await Kunci.lewatDialogSistem(() => _ch.invokeMethod<String>('timelinePilih'));
      if (p == null) return null;
      final f = File(p), besar = await f.length();
      final j = await Server.kirimBerkas(
        _jalur,
        f,
        maju: (n) => maju?.call(besar == 0 ? 1 : n / besar),
      );
      return (kunjungan: j.angka('kunjungan') ?? 0, perjalanan: j.angka('perjalanan') ?? 0);
    } on PlatformException catch (e) {
      throw GalatServer(e.message ?? 'Berkasnya tidak terbaca.', 422);
    } finally {
      await _bersihkan();
    }
  }

  /// False = tidak jadi disimpan. [maju] = jumlah byte yang sudah terunduh.
  static Future<bool> ekspor({void Function(int)? maju}) async {
    await _bersihkan();
    try {
      final f = File('${(await _folder()).path}/Timeline.json');
      await Server.unduhKe(_jalur, f, maju: maju);
      if (!await _utuh(f)) throw const GalatServer('Unduhannya terputus. Coba lagi.', 0);
      final ya = await Kunci.lewatDialogSistem<bool?>(
        () => _ch.invokeMethod<bool>('timelineSimpan', {'jalur': f.path}),
      );
      return ya ?? false;
    } on PlatformException catch (e) {
      throw GalatServer(e.message ?? 'Berkasnya tidak bisa disimpan.', 422);
    } finally {
      await _bersihkan();
    }
  }

  /// Panjangnya tidak diketahui dari awal, jadi ujungnya yang diperiksa.
  static Future<bool> _utuh(File f) async {
    final n = await f.length();
    if (n < 2) return false;
    final r = await f.open();
    try {
      await r.setPosition(n - 1);
      return await r.readByte() == 0x7D;
    } finally {
      await r.close();
    }
  }

  static Future<void> bukaPeta(Peta x) async {
    try {
      await _ch.invokeMethod<bool>('bukaPeta', {
        'url': Uri.https('www.google.com', '/maps/search/', {
          'api': '1',
          'query': '${x['lat']},${x['lon']}',
          'query_place_id': x.teks('placeId'),
        }).toString(),
      });
    } catch (_) {}
  }
}
