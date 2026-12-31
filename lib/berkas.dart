import 'package:flutter/services.dart';

/// Dokumen yang dibagikan ke aplikasi ini dari luar — PDF, DOCX, PPT, XLS.
///
/// ## Kenapa terpisah dari jalur impor JSON
///
/// Keduanya sama-sama masuk lewat lembar "Bagikan", tapi nasibnya berlawanan:
///
/// | | Isi berkas | Yang terjadi |
/// |---|---|---|
/// | JSON/teks | DIURAI jadi tugas & keinginan | berkasnya dibuang |
/// | Dokumen | tak disentuh sama sekali | berkasnya DISIMPAN |
///
/// Menyatukannya berarti satu layar yang separuh mengurai dan separuh
/// menyalin, dengan cabang di mana-mana. Yang dokumen bahkan tak pernah dibaca
/// isinya — aplikasi ini tak punya urusan dengan apa yang ada di dalam PDF.
///
/// Berkasnya disalin ke cache SEKETIKA saat intent tiba: izin baca URI dari
/// lembar berbagi cuma dipinjamkan selama Activity penerimanya hidup, dan di
/// antara "dibagikan" dan "user memilih blok" ada layar, gulir, dan kadang
/// pikiran berubah.
class BerkasMasuk {
  static const _ch = MethodChannel('workspace/native');

  /// Dokumen yang sedang menunggu dipilihkan bloknya, atau null.
  ///
  /// TIDAK mengosongkan titipannya — penyalinan baru terjadi sesudah user
  /// memilih. Yang mengosongkan [simpanKe] dan [buang].
  static Future<({String nama, int ukuran})?> menunggu() async {
    try {
      final m = await _ch.invokeMethod<Map<Object?, Object?>>('dokMasuk');
      if (m == null) return null;
      final nama = (m['nama'] ?? '').toString();
      if (nama.isEmpty) return null;
      return (nama: nama, ukuran: (m['ukuran'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return null;
    }
  }

  /// Pindahkan dokumen yang menunggu ke [folder]. Melempar String kalau gagal.
  ///
  /// Nama yang bentrok diberi akhiran angka di sisi Android, bukan ditimpa:
  /// dua berkas berbeda dengan nama sama itu wajar — "Slide.pdf" dari dua
  /// pertemuan — dan menimpa diam-diam menghapus yang lama tanpa jejak.
  static Future<({String jalur, String nama, int ukuran})> simpanKe(
      String folder) async {
    try {
      final m = await _ch
          .invokeMethod<Map<Object?, Object?>>('dokSimpan', {'folder': folder});
      if (m == null) throw 'Dokumennya tak bisa disimpan.';
      return (
        jalur: (m['jalur'] ?? '').toString(),
        nama: (m['nama'] ?? '').toString(),
        ukuran: (m['ukuran'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException catch (e) {
      throw e.message ?? 'Dokumennya tak bisa disimpan.';
    }
  }

  /// Buang dokumen yang menunggu tanpa menyimpannya.
  static Future<void> buang() async {
    try {
      await _ch.invokeMethod('dokBuang');
    } catch (_) {}
  }

  /// Buka berkas dengan aplikasi lain (pembaca PDF, Word, dan sebagainya).
  ///
  /// Aplikasi ini TIDAK menampilkan isi dokumen sendiri, dan itu disengaja:
  /// pembaca PDF yang layak sudah ada di HP mana pun, dan menirunya seadanya
  /// cuma menghasilkan pembaca yang lebih buruk.
  static Future<bool> buka(String jalur) async {
    try {
      return await _ch.invokeMethod<bool>('bukaBerkas', {'jalur': jalur}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Ukuran terbaca manusia.
  static String ukuranTeks(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
