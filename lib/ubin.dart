import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' show Client;
import 'package:path_provider/path_provider.dart';

import 'screens/about.dart' show kVersi;

/// Gambar peta (ubin) dari OpenStreetMap.
///
/// Syarat pakainya dua: User-Agent yang menyebut nama aplikasi, dan ubin yang
/// disimpan supaya tidak diminta berulang. Yang terkirim ke sana hanya nomor
/// ubin yang tampil, tanpa titik lokasi, sesi, atau nama. Galatnya diam:
/// alamat ubin menunjukkan daerahnya, jadi tidak boleh masuk log.
class Ubin {
  static const _asli = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const kredit = '© OpenStreetMap';
  static const agen = 'PersonalDailyRecord/$kVersi (Android; com.hadi.workspace)';

  /// Diganti uji supaya tidak ada yang meminta ke server sungguhan.
  @visibleForTesting
  static String? alamatUji;
  static String get alamat => alamatUji ?? _asli;

  static Future<MapCachingProvider> _simpanan() async =>
      BuiltInMapCachingProvider.getOrCreateInstance(
        cacheDirectory: '${(await getTemporaryDirectory()).path}/peta',
        maxCacheSize: 150 * 1000 * 1000,
      );

  /// [klien] milik pemanggil: lapisan ubin membuang penyedianya tiap kali ia
  /// lepas, padahal petanya bisa tampil lagi (keluar lalu masuk).
  static Future<TileProvider> penyedia(Client klien) async {
    MapCachingProvider? s;
    try {
      s = await _simpanan();
    } catch (_) {}
    return NetworkTileProvider(
      headers: {'User-Agent': agen},
      httpClient: klien,
      silenceExceptions: true,
      attemptDecodeOfHttpErrorResponses: false,
      cachingProvider: s ?? const DisabledMapCachingProvider(),
    );
  }

  /// Ubin yang tersimpan menunjukkan daerah yang pernah dibuka, jadi ikut
  /// dibuang bersama riwayat lokasinya.
  static Future<void> buang() async {
    try {
      final d = Directory('${(await getTemporaryDirectory()).path}/peta');
      if (!await d.exists()) return;
      final s = await _simpanan();
      // Penulisnya isolate sendiri. Kalau ia tidak menjawab, foldernya tetap
      // dibuang di bawah.
      if (s is BuiltInMapCachingProvider) {
        await s.destroy().timeout(const Duration(seconds: 3), onTimeout: () {});
      }
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }
}
