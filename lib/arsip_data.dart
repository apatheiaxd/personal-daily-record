import 'models.dart';

/// Pembentuk isi arsip `Data/Arsip-lama/<waktu>...`.
///
/// Semua fungsi di sini MURNI: menerima state dan mengembalikan peta JSON atau
/// teks, tanpa menyentuh berkas. Urutan tulis ke disk (arsip dulu, state
/// belakangan) ada di `Store`; di sini hanya bentuk isinya, supaya bentuk itu
/// bisa diuji tanpa folder.

/// Dua jenis Reset di Settings. Satu jenis tidak pernah menyentuh jenis lain.
enum JenisReset {
  workspace('workspace', 'Workspace'),
  catatan('catatan', 'Catatan');

  const JenisReset(this.kode, this.label);

  /// Dipakai di nama folder arsip: `<waktu>-reset-<kode>`.
  final String kode;

  /// Nama yang tampil ke pemakai.
  final String label;
}

String _waktu(DateTime t) => t.toIso8601String();

/// `blocks-lama.json` milik Reset Workspace: setiap To Do Block di state,
/// aktif maupun arsip, apa adanya. Isi tugasnya ada di `Todo/` (folder
/// `Data/Todo` yang ikut dipindahkan).
Map<String, dynamic> bentukBlocksLama(AppState s, {required DateTime kini}) => {
  'format': 'pdr-reset-workspace',
  'versi': 1,
  'dibuat': _waktu(kini),
  'tanggalPdr': s.tanggal,
  'blocks': [
    for (final b in s.blocks)
      if (b.type == BlockType.todo) b.toJson(),
  ],
};

/// `catatan-lama.json` milik Reset Catatan: setiap blok Catatan apa adanya,
/// termasuk daftar rekaman, foto, dan lampirannya.
Map<String, dynamic> bentukCatatanLama(AppState s, {required DateTime kini}) =>
    {
      'format': 'pdr-reset-catatan',
      'versi': 1,
      'dibuat': _waktu(kini),
      'catatan': [for (final c in s.catatan) c.toJson()],
    };

/// `catatan-hilang.json`: blok Catatan yang foldernya tidak ada lagi.
///
/// [folderDicari] memetakan id catatan ke jalur folder yang diperiksa, supaya
/// kelak terlihat kenapa catatan itu dianggap hilang. Isi teks catatan hanya
/// tersimpan di sini sesudah catatan dikeluarkan dari aplikasi.
Map<String, dynamic> bentukCatatanHilang(
  List<Catatan> catatan,
  Map<String, List<String>> folderDicari, {
  required DateTime kini,
}) => {
  'format': 'pdr-catatan-hilang',
  'versi': 1,
  'dibuat': _waktu(kini),
  'alasan': 'folder tidak ada',
  'catatan': [for (final c in catatan) c.toJson()],
  'folderDicari': {
    for (final c in catatan) c.id: folderDicari[c.id] ?? const <String>[],
  },
};

/// Ukuran berkas dalam B, KB, atau MB, untuk kabar kepada pemakai.
String teksUkuran(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / 1048576).toStringAsFixed(1)} MB';
}

const _penutup =
    'Aplikasi tidak pernah membaca atau mengubah folder ini. Hanya tombol\n'
    'Bersihkan file lama di Settings yang bisa menghapusnya, sesudah kamu\n'
    'mengetik RESET. Kamu boleh menyimpannya, memindahkannya, atau\n'
    'menghapusnya sendiri lewat file manager kapan saja.\n';

/// `README.txt` folder arsip Reset: apa yang dikosongkan dan di mana datanya.
String readmeReset(String cap, JenisReset j) {
  final isi = switch (j) {
    JenisReset.workspace =>
      '- blocks-lama.json: semua To Do Block (aktif dan arsip) beserta\n'
          '  namanya.\n'
          '- Todo/: folder Data/Todo utuh, berisi belum.json, selesai.json, dan\n'
          '  README.txt tiap block. Hanya ada kalau folder itu berhasil\n'
          '  dipindahkan; kalau tidak, ia masih di Data/Todo.\n',
    JenisReset.catatan =>
      '- catatan-lama.json: semua blok Catatan beserta isi teks dan daftar\n'
          '  rekaman, foto, dan lampirannya.\n'
          '- Catatan/: folder Data/Catatan utuh, berisi catatan.txt, rekaman,\n'
          '  foto, dan lampiran. Hanya ada kalau folder itu berhasil\n'
          '  dipindahkan; kalau tidak, ia masih di Data/Catatan.\n',
  };
  return 'Arsip data lama Personal Daily Record\n'
      'Dibuat otomatis pada $cap saat Reset ${j.label}.\n'
      '\n'
      'Isi folder ini:\n'
      '- state-sebelum-reset.json: salinan utuh state.json persis sebelum\n'
      '  reset. Semua data aplikasi saat itu ada di sini.\n'
      '$isi'
      '\n'
      'Reset ${j.label} tidak menyentuh jenis data lain.\n'
      '\n'
      '$_penutup';
}

/// `README.txt` folder arsip catatan yang foldernya tidak ada.
String readmeCatatanHilang(String cap) =>
    'Arsip data lama Personal Daily Record\n'
    'Dibuat otomatis pada $cap karena folder Catatan tidak ditemukan.\n'
    '\n'
    'Isi folder ini:\n'
    '- catatan-hilang.json: judul, isi teks, dan daftar rekaman, foto, serta\n'
    '  lampiran blok Catatan yang foldernya sudah tidak ada di Data/Catatan.\n'
    '  Blok itu dikeluarkan dari aplikasi; teksnya hanya tersimpan di berkas\n'
    '  ini. Bagian "folderDicari" menyebut folder yang diperiksa untuk tiap\n'
    '  blok. Berkas rekaman, foto, dan lampiran aslinya tidak ada di sini\n'
    '  karena sudah tidak ada di tempatnya.\n'
    '\n'
    '$_penutup';
