import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import 'arsip_data.dart';
import 'migrasi_workspace.dart';
import 'models.dart';
import 'personal.dart';
import 'rekam.dart';
import 'todo.dart';

// Hasil Store.pindahTask; enum-nya di todo.dart karena pemeriksaan murninya
// ada di sana, dan todo.dart tidak boleh mengimpor store.dart.
export 'todo.dart' show HasilPindah;
// Jenis Reset dipakai layar Settings dan dialognya lewat Store.reset.
export 'arsip_data.dart' show JenisReset;

/// Penyimpanan dua lapis (keputusan 2026-08-04):
///
///   1. STATE KERJA — satu file `state.json` di folder internal aplikasi.
///      Inilah yang dibaca dan ditulis aplikasi sehari-hari.
///
///   2. SNAPSHOT HARIAN — satu file JSON per hari di `Data/YYYY/MM/`.
///      Ini cadangan lengkap sekaligus jendela baca dari luar. Aplikasi TIDAK
///      bergantung padanya untuk berjalan; ia boleh dipindah, dibaca, atau
///      diarsipkan tanpa mengganggu apa pun.
///
/// Satu hari = satu file dipilih (bukan satu pekan) karena kalau satu file
/// rusak, yang hilang cuma satu hari.
class Store {
  static Directory? _root;

  static Future<Directory> _dir() async {
    if (_root != null) return _root!;
    // getExternalStorageDirectory() dipakai lebih dulu supaya file snapshot
    // bisa dijangkau lewat kabel/file manager tanpa izin penyimpanan apa pun.
    // Kalau tak tersedia, jatuh ke folder internal — aplikasi tetap jalan,
    // cuma snapshotnya lebih sulit diambil dari luar.
    Directory d;
    try {
      d =
          (await getExternalStorageDirectory()) ??
          await getApplicationDocumentsDirectory();
    } catch (_) {
      d = await getApplicationDocumentsDirectory();
    }
    _root = d;
    return d;
  }

  /// Lupakan folder yang sudah di-cache. HANYA untuk uji.
  ///
  /// [_root] di-cache karena di aplikasi sungguhan folder datanya tak pernah
  /// berubah sepanjang hidup proses. Di uji ia berubah tiap berkas uji —
  /// masing-masing memakai folder sementara sendiri — dan cache yang tak
  /// dilupakan membuat SELURUH uji sesudah yang pertama menulis ke folder milik
  /// uji pertama, yang sudah dihapus tearDown-nya. Gejalanya di Windows berupa
  /// PathAccessException saat mengganti nama berkas, dan yang membingungkan:
  /// uji-uji itu LOLOS kalau dijalankan sendirian.
  ///
  /// Ikut dilupakan: cache README To Do Block dan antrean penyimpanan.
  /// Keduanya milik folder yang lama.
  @visibleForTesting
  static void lupakanFolder() {
    _root = null;
    _readmeTertulis.clear();
    _antreanSimpan = Future<void>.value();
    _menungguMuat = false;
    _muatKosong = false;
    _penyimpananSehat = false;
    bacaBerkasState = _bacaBerkasAsli;
    pindahFolderReset = _pindahFolderAsli;
  }

  /// Cara `state.json` dibaca. Hanya uji yang menggantinya, untuk meniru
  /// galat baca yang tak bisa dibuat sungguhan di folder sementara.
  /// Dikembalikan ke aslinya oleh [lupakanFolder].
  @visibleForTesting
  static Future<List<int>> Function(File f) bacaBerkasState = _bacaBerkasAsli;

  static Future<List<int>> _bacaBerkasAsli(File f) => f.readAsBytes();

  /// Cara Reset memindahkan folder datanya ke arsip. Hanya uji yang
  /// menggantinya, untuk meniru pemindahan yang gagal (folder terkunci,
  /// penyimpanan penuh) yang tak bisa dibuat sungguhan di folder sementara.
  /// Dikembalikan ke aslinya oleh [lupakanFolder].
  @visibleForTesting
  static Future<void> Function(Directory dari, String ke) pindahFolderReset =
      _pindahFolderAsli;

  static Future<void> _pindahFolderAsli(Directory dari, String ke) async {
    await dari.rename(ke);
  }

  static Future<File> _stateFile() async =>
      File('${(await _dir()).path}/state.json');

  /// Folder satu To Do Block: `Data/Todo/<idFolder(blockId)>`.
  ///
  /// Memakai ID block, bukan namanya, beda dari folder Catatan: nama block
  /// boleh kembar dan boleh berganti, ID tidak. Nama yang terbaca manusia
  /// ada di `README.txt` di dalamnya.
  static Future<String> folderTodo(String blockId) async =>
      _jalurTodo((await _dir()).path, blockId);

  static String _jalurTodo(String akar, String blockId) =>
      '$akar/Data/Todo/${idFolder(blockId)}';

  /// Lokasi snapshot: Data/2026/08/2026-08-04.json
  static Future<File> snapshotFile(String tanggal) async {
    final th = tanggal.substring(0, 4);
    final bl = tanggal.substring(5, 7);
    final d = Directory('${(await _dir()).path}/Data/$th/$bl');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/$tanggal.json');
  }

  static Future<String> lokasiData() async => '${(await _dir()).path}/Data';

  /// Folder satu blok Catatan: `Data/Catatan/<nama blok>/`.
  ///
  /// ## SATU folder per blok, berisi segalanya
  ///
  /// ```
  /// Data/Catatan/Kalkulus Lanjut/
  ///   catatan.txt
  ///   2026-08-23 09.05.07.m4a
  ///   2026-08-23 09.41.22.jpg
  /// ```
  ///
  /// Sampai 3.5.1 isinya terpecah dua: `Data/Rekaman/<blok>/` dan
  /// `Data/Foto/<blok>/`. Pemecahan itu rapi dilihat dari sisi program —
  /// sejenis berkumpul dengan sejenis — dan salah dilihat dari sisi
  /// pemakainya, yang bekerja per TOPIK, bukan per jenis berkas. Mengambil
  /// satu mata kuliah keluar berarti mengunjungi dua tempat dan menggabungkan
  /// sendiri.
  ///
  /// Sekarang satu folder = satu blok = satu hal yang bisa disalin ke mana pun
  /// dalam satu gerakan, tanpa perlu tahu apa pun tentang aplikasi ini.
  ///
  /// Nama berkas di dalamnya CUKUP timestamp — nama bloknya sudah jadi nama
  /// foldernya, dan mengulanginya di tiap berkas cuma memanjangkan nama tanpa
  /// menambah satu pun informasi baru.
  static Future<String> folderCatatan(String namaBlok) async =>
      '${(await _dir()).path}/Data/Catatan/${Rekam.bersih(namaBlok)}';

  /// Tulis isi catatan sebagai berkas teks di dalam folder bloknya.
  ///
  /// Teks biasa, bukan JSON: berkas ini ada supaya bisa dibaca siapa pun di
  /// mana pun — editor apa pun, tanpa aplikasi ini, tanpa alat bantu. Yang
  /// membacanya bisa manusia, bisa program lain; keduanya tak perlu tahu
  /// bentuk data internal aplikasi.
  ///
  /// Catatan yang dikosongkan membuat berkasnya DIHAPUS, bukan disisakan
  /// kosong — folder yang penuh berkas 0 byte terbaca sebagai berantakan.
  static Future<void> tulisCatatanTxt(Catatan c) async {
    try {
      final f = File('${await folderCatatan(c.tajuk)}/catatan.txt');
      final isi = c.isi.trim();
      if (isi.isEmpty) {
        if (await f.exists()) await f.delete();
        return;
      }
      await f.parent.create(recursive: true);
      // Judul ikut ditulis di puncak: berkas ini akan dibaca di tempat yang
      // tak punya konteks folder, misalnya sesudah disalin sendirian.
      await f.writeAsString('${c.tajuk}\n\n$isi\n');
    } catch (_) {
      // Berkas pendamping tak boleh menggagalkan penyimpanan data utamanya.
    }
  }

  // ─────────────────── rekaman yang terputus ───────────────────

  static Future<File> _tandaFile() async =>
      File('${(await _dir()).path}/rekam_jalan.json');

  /// Catat bahwa ada rekaman yang SEDANG berjalan.
  ///
  /// Ditulis ke berkas kecil terpisah, bukan ke `state.json`. Alasannya: yang
  /// ingin diselamatkan justru keadaan saat aplikasi MATI MENDADAK, dan
  /// state.json ditulis ulang seutuhnya tiap penyimpanan — menaruh penanda di
  /// sana berarti bergantung pada penulisan besar yang mungkin tak sempat
  /// terjadi.
  static Future<void> tandaiRekamJalan({
    required String blokId,
    required String jalur,
    required int mulaiMs,
  }) async {
    try {
      await (await _tandaFile()).writeAsString(
        jsonEncode({'blokId': blokId, 'jalur': jalur, 'mulaiMs': mulaiMs}),
      );
    } catch (_) {}
  }

  /// Baca penanda rekaman berjalan TANPA menghapusnya.
  ///
  /// Dipakai layar Catatan untuk menyambung ulang ke rekaman yang masih hidup
  /// saat aplikasi dibuka lagi. Bedanya dengan [pulihkanRekaman] justru di
  /// penghapusan itu: yang ini tak boleh mengubah apa pun, karena rekamannya
  /// belum selesai dan penandanya masih dibutuhkan kalau aplikasi mati lagi.
  static Future<({String blokId, String jalur, int mulaiMs})?>
  bacaTandaRekam() async {
    try {
      final f = await _tandaFile();
      if (!await f.exists()) return null;
      final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()));
      final blokId = (j['blokId'] ?? '') as String;
      final jalur = (j['jalur'] ?? '') as String;
      if (blokId.isEmpty || jalur.isEmpty) return null;
      final mulai = j['mulaiMs'];
      return (
        blokId: blokId,
        jalur: jalur,
        mulaiMs: mulai is num ? mulai.toInt() : 0,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> hapusTandaRekam() async {
    try {
      final f = await _tandaFile();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Selamatkan rekaman yang terputus karena aplikasinya mati mendadak.
  ///
  /// ## Kenapa ini ada
  ///
  /// Penghemat baterai bawaan OEM membunuh proses aplikasi tanpa peringatan,
  /// bahkan yang punya layanan latar depan. Kalau itu terjadi di tengah
  /// merekam, `berhenti()` tak pernah dipanggil — jadi tak ada yang menambahkan
  /// entri rekaman ke bloknya, dan berkas berisi puluhan menit kuliah tergeletak
  /// di folder tanpa satu pun yang menunjuknya. Dari sisi pemakainya, rekamannya
  /// "hilang".
  ///
  /// Yang dilakukan di sini: baca penanda, kalau berkasnya ada dan berisi,
  /// daftarkan ke bloknya. Durasinya DIPERKIRAKAN dari ukuran berkas — 96 kbps
  /// mono berarti 12.000 byte per detik. Perkiraan yang meleset beberapa detik
  /// jauh lebih baik daripada rekaman yang tak terdaftar sama sekali.
  ///
  /// ## Rekaman yang MASIH berjalan bukan urusannya
  ///
  /// Layanan perekam sengaja hidup lebih lama daripada layar aplikasi — itu
  /// memang gunanya. Jadi saat aplikasi dibuka lagi, penanda yang ada belum
  /// tentu berarti "rekamannya terputus"; jauh lebih sering artinya "rekamannya
  /// masih jalan".
  ///
  /// Versi sebelumnya tak membedakan keduanya: ia mendaftarkan berkas yang
  /// MASIH DITULIS sebagai rekaman selesai lalu menghapus penandanya. Sesudah
  /// itu tak ada satu pun yang tahu ada rekaman berjalan — layarnya tampak
  /// kosong, tombol rekam ditekan lagi, dan lahirlah berkas kedua yang tumpang
  /// tindih dengan yang pertama. Itu cacat 16.14.
  ///
  /// [sedangJalan] disuntikkan, bukan ditanyakan sendiri, supaya kedua
  /// cabangnya bisa diuji tanpa perangkat. Kalau null, barulah bertanya ke
  /// [Rekam.jalan].
  ///
  /// Mengembalikan nama blok tempat rekaman dipulihkan, atau null.
  static Future<String?> pulihkanRekaman(
    AppState s, {
    bool? sedangJalan,
  }) async {
    try {
      final f = await _tandaFile();
      if (!await f.exists()) return null;

      // Masih merekam? Tinggalkan apa adanya — penandanya masih dibutuhkan,
      // dan berkasnya belum boleh diukur.
      if (sedangJalan ?? await Rekam.jalan()) return null;
      final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()));
      await f.delete();

      final jalur = (j['jalur'] ?? '') as String;
      final blokId = (j['blokId'] ?? '') as String;
      if (jalur.isEmpty || blokId.isEmpty) return null;

      final berkas = File(jalur);
      if (!await berkas.exists()) return null;
      final ukuran = await berkas.length();
      // Ambang yang sama dengan sisi Android: di bawah ini tak ada suara.
      if (ukuran < 8 * 1024) {
        await berkas.delete();
        return null;
      }

      final blok = s.catatan.where((e) => e.id == blokId).firstOrNull;
      if (blok == null) return null;

      // Sudah terdaftar? Bisa terjadi kalau penandanya gagal dihapus padahal
      // rekamannya berakhir normal.
      if (blok.rekaman.any((e) => e.berkas == jalur)) return null;

      final nama = jalur.split('/').last.split(r'').last;
      final titik = nama.lastIndexOf('.');
      blok.rekaman.add(
        Rekaman(
          nama: titik > 0 ? nama.substring(0, titik) : nama,
          berkas: jalur,
          durasiMs: (ukuran / 12000 * 1000).round(),
        ),
      );
      blok.ubahAt = DateTime.now().millisecondsSinceEpoch;
      await save(s);
      return blok.tajuk;
    } catch (_) {
      return null;
    }
  }

  /// Buang entri yang berkasnya sudah tak ada.
  ///
  /// Kebalikan dari [sapuBerkasYatim], dan pasangannya yang wajib: kalau folder
  /// blok memang dibuat supaya bisa dibuka dan diatur manusia, maka manusia
  /// juga akan MEMINDAHKAN dan MENGHAPUS isinya. Entri yang tertinggal
  /// menunjuk berkas yang tak ada cuma bisa gagal saat ditekan, dan kegagalan
  /// itu terbaca seolah rekamannya rusak.
  ///
  /// ## Kenapa foldernya diperiksa lebih dulu
  ///
  /// Ini fungsi yang MENGHAPUS, jadi kesalahannya tak bisa dibatalkan. Bahaya
  /// yang nyata bukan berkas yang benar-benar hilang, melainkan folder yang
  /// gagal dibaca sesaat — kartu SD belum ter-mount, izin sedang dicabut,
  /// penyimpanan sedang sibuk. Kalau itu ditafsirkan sebagai "semua berkasnya
  /// hilang", seluruh rekaman kuliah lenyap dari aplikasi dalam satu kali buka.
  ///
  /// Aturannya karena itu dibalik: **entri hanya dibuang kalau foldernya ADA
  /// dan berkasnya tidak.** Folder yang tak ada, atau yang gagal dibaca,
  /// berarti aplikasi sedang tak tahu apa-apa — dan tak tahu bukan alasan
  /// untuk menghapus.
  ///
  /// [kecuali] melewati berkas yang sedang direkam: ia sudah ada di disk, tapi
  /// pemeriksaannya tak perlu dan risikonya tak berguna.
  ///
  /// Mengembalikan jumlah entri yang dibuang.
  static Future<int> sapuEntriHantu(AppState s, {String? kecuali}) async {
    var buang = 0;
    for (final c in s.catatan) {
      final Directory d;
      try {
        d = Directory(await folderCatatan(c.tajuk));
        if (!await d.exists()) continue;
      } catch (_) {
        continue;
      }

      Future<bool> hilang(String jalur) async {
        if (kecuali != null && _samaJalur(jalur, kecuali)) return false;
        try {
          return !await File(jalur).exists();
        } catch (_) {
          // Gagal memeriksa bukan berarti hilang.
          return false;
        }
      }

      final rekamanBuang = <int>[];
      for (var i = 0; i < c.rekaman.length; i++) {
        if (await hilang(c.rekaman[i].berkas)) rekamanBuang.add(i);
      }
      final fotoBuang = <int>[];
      for (var i = 0; i < c.foto.length; i++) {
        if (await hilang(c.foto[i].berkas)) fotoBuang.add(i);
      }
      final lampiranBuang = <int>[];
      for (var i = 0; i < c.lampiran.length; i++) {
        if (await hilang(c.lampiran[i].berkas)) lampiranBuang.add(i);
      }

      // Dibuang dari belakang supaya indeks yang belum dipakai tak bergeser.
      for (final i in rekamanBuang.reversed) {
        c.rekaman.removeAt(i);
      }
      for (final i in fotoBuang.reversed) {
        c.foto.removeAt(i);
      }
      for (final i in lampiranBuang.reversed) {
        c.lampiran.removeAt(i);
      }
      buang += rekamanBuang.length + fotoBuang.length + lampiranBuang.length;
    }
    if (buang > 0) await save(s);
    return buang;
  }

  // ─────────────────── catatan yang foldernya hilang ───────────────────

  /// Umur minimal sebuah blok Catatan (sejak diubah) sebelum foldernya yang
  /// tak ada boleh dianggap hilang. Blok yang baru ditulis mungkin belum sempat
  /// membuat foldernya.
  static const graceCatatanMs = 10 * 60 * 1000;

  /// `state.json` terakhir benar-benar DIBACA dan diurai menjadi [AppState].
  ///
  /// False sebelum ada pemuatan, di jalur state kosong (berkas tidak ada atau
  /// kosong), di jalur state rusak (arsip `state-rusak.json`), dan sesudah
  /// [lupakanFolder]. Pengaman utama [sapuCatatanHilang]: kartu SD yang belum
  /// ter-mount atau izin yang dicabut sesaat membuat SEMUA folder tampak
  /// hilang, dan itu bukan alasan mengeluarkan catatan.
  static bool get penyimpananSehat => _penyimpananSehat;
  static bool _penyimpananSehat = false;

  /// Blok ini seharusnya sudah punya folder: ada teks (ditulis ke
  /// `catatan.txt`) atau rekaman, foto, lampiran. Blok yang cuma berjudul
  /// belum pernah menulis berkas apa pun, jadi tak punya folder dan tak pernah
  /// dianggap hilang.
  static bool _mengharapkanFolder(Catatan c) =>
      c.isi.trim().isNotEmpty ||
      c.rekaman.isNotEmpty ||
      c.foto.isNotEmpty ||
      c.lampiran.isNotEmpty;

  /// Keluarkan blok Catatan yang foldernya sudah tidak ada, ke arsip.
  ///
  /// Foldernya dihapus atau dipindah lewat file manager, dan keputusan
  /// pemiliknya: catatan itu ikut hilang dari aplikasi. Sebelum dikeluarkan,
  /// seluruh isinya (judul, teks, daftar rekaman, foto, lampiran) disimpan ke
  /// `Data/Arsip-lama/<waktu>/catatan-hilang.json`. Berkas aslinya sudah tidak
  /// ada, jadi teks di arsip itulah satu-satunya salinannya.
  ///
  /// Berbeda dari [sapuEntriHantu] yang hanya menyapu atribut di folder yang
  /// ADA. Karena ini mengeluarkan seluruh catatan, semua pengaman harus
  /// terpenuhi, dan satu saja yang gagal membuat hasilnya 0 tanpa menyentuh apa
  /// pun:
  ///
  /// 1. [penyimpananSehat]: `state.json` terbaca normal pada pemuatan terakhir.
  /// 2. `state.json` ada sekarang, dan folder `Data` ada.
  /// 3. Per blok: tidak termasuk [kecualiId] (yang sedang direkam), seharusnya
  ///    punya folder ([_mengharapkanFolder]), sudah lewat [graceCatatanMs]
  ///    sejak diubah, dan TIDAK ada satu pun folder calonnya: folder menurut
  ///    judul, ditambah folder induk tiap berkas rekaman, foto, lampiran. Folder
  ///    yang gagal diperiksa dianggap ada.
  ///
  /// Urutan tulis: arsip lebih dulu, `state.json` belakangan. Mati di
  /// tengahnya meninggalkan catatan di aplikasi dan arsip yang sudah ada;
  /// sapuan berikutnya mengarsipkan lagi ke folder baru, dan kembarnya tak
  /// berbahaya. Blok yang berubah selagi arsip ditulis (`ubahAt` bergeser)
  /// dibiarkan di aplikasi.
  ///
  /// Mengembalikan jumlah blok yang dikeluarkan.
  static Future<int> sapuCatatanHilang(
    AppState s, {
    DateTime? kini,
    Set<String> kecualiId = const {},
  }) async {
    if (!_penyimpananSehat || _menungguMuat) return 0;
    final waktu = kini ?? DateTime.now();
    final String akar;
    try {
      akar = (await _dir()).path;
      if (!await File('$akar/state.json').exists()) return 0;
      if (!await Directory('$akar/Data').exists()) return 0;
    } catch (_) {
      return 0;
    }

    final hilang = <Catatan>[];
    final dicari = <String, List<String>>{};
    for (final c in [...s.catatan]) {
      if (kecualiId.contains(c.id) || !_mengharapkanFolder(c)) continue;
      if (waktu.millisecondsSinceEpoch - c.ubahAt < graceCatatanMs) continue;
      final calon = <String>{
        await folderCatatan(c.tajuk),
        for (final r in c.rekaman) File(r.berkas).parent.path,
        for (final f in c.foto) File(f.berkas).parent.path,
        for (final l in c.lampiran) File(l.berkas).parent.path,
      }.toList();
      var ada = false;
      for (final jalur in calon) {
        try {
          if (await Directory(jalur).exists()) {
            ada = true;
            break;
          }
        } catch (_) {
          // Gagal memeriksa berarti tidak tahu, dan tidak tahu bukan alasan
          // mengeluarkan catatan.
          ada = true;
          break;
        }
      }
      if (ada) continue;
      hilang.add(c);
      dicari[c.id] = calon;
    }
    if (hilang.isEmpty) return 0;

    // Isi arsip dan tanda "belum berubah" diambil pada saat yang sama, sebelum
    // jeda async pertama: yang diarsipkan persis yang nanti dikeluarkan.
    final ubahSaat = {for (final c in hilang) c.id: c.ubahAt};
    final isiArsip = const JsonEncoder.withIndent(
      '  ',
    ).convert(bentukCatatanHilang(hilang, dicari, kini: waktu));
    try {
      final a = await _folderArsipBaru(akar, waktu);
      await _tulisLewatTmp(
        File('${a.folder.path}/catatan-hilang.json'),
        isiArsip,
      );
      await _tulisLewatTmp(
        File('${a.folder.path}/README.txt'),
        readmeCatatanHilang(a.cap),
      );
    } catch (_) {
      return 0;
    }

    final keluar = <int, Catatan>{};
    for (var i = 0; i < s.catatan.length; i++) {
      final c = s.catatan[i];
      if (ubahSaat[c.id] == c.ubahAt) keluar[i] = c;
    }
    if (keluar.isEmpty) return 0;
    final dikeluarkan = keluar.values.toSet();
    s.catatan.removeWhere(dikeluarkan.contains);
    try {
      await save(s);
    } catch (_) {
      // state.json tak tertulis: kembalikan ke tempatnya supaya memori dan
      // berkas tetap sama. Sapuan berikutnya mencoba lagi.
      for (final e in keluar.entries) {
        s.catatan.insert(
          e.key > s.catatan.length ? s.catatan.length : e.key,
          e.value,
        );
      }
      return 0;
    }
    return keluar.length;
  }

  /// Daftarkan berkas di folder blok yang belum dikenal aplikasi.
  ///
  /// ## Kenapa perlu, padahal sudah ada pemulihan lewat penanda
  ///
  /// Penanda cuma tahu SATU berkas — yang sedang direkam saat aplikasi mati.
  /// Yang ini menyapu apa pun: foto yang gagal terdaftar karena aplikasi
  /// ditutup tepat setelah jepretan, rekaman dari versi lama yang entah
  /// bagaimana terlepas, dan — ini yang paling berguna — berkas yang KAMU
  /// SALIN SENDIRI ke folder blok dari komputer.
  ///
  /// Yang terakhir itu bukan efek samping. Susunan satu-folder-per-blok memang
  /// dibuat supaya bisa dibuka dan disalin manusia; kalau aplikasi lalu
  /// mengabaikan apa yang ditaruh di sana, susunannya cuma setengah jujur.
  ///
  /// TIDAK boleh dijalankan saat ada rekaman berlangsung — berkas yang sedang
  /// ditulis akan ikut terdaftar dengan durasi yang salah.
  ///
  /// Mengembalikan jumlah berkas yang baru dikenali.
  /// Dua jalur menunjuk berkas yang sama?
  ///
  /// Ditanyakan ke sistem berkas, bukan dibandingkan sebagai teks. Jalur yang
  /// disusun kode memakai `/`, sedangkan [Directory.list] menjawab dengan
  /// pemisah milik sistem — di Android keduanya sama, di mesin uji tidak.
  /// Perbandingan teks yang tak pernah cocok adalah penjaga yang tak pernah
  /// bekerja, dan penjaga begitu lolos uji tanpa pernah menjaga apa pun.
  static bool _samaJalur(String a, String b) {
    if (a == b) return true;
    try {
      return FileSystemEntity.identicalSync(a, b);
    } catch (_) {
      return false;
    }
  }

  static Future<int> sapuBerkasYatim(AppState s, {String? kecuali}) async {
    var n = 0;
    for (final c in s.catatan) {
      try {
        final d = Directory(await folderCatatan(c.tajuk));
        if (!await d.exists()) continue;

        final dikenal = {
          ...c.rekaman.map((e) => e.berkas),
          ...c.foto.map((e) => e.berkas),
          ...c.lampiran.map((e) => e.berkas),
        };

        await for (final e in d.list()) {
          if (e is! File) continue;
          if (dikenal.contains(e.path)) continue;
          // Berkas yang SEDANG ditulis dilewati. Ukurannya masih bertambah,
          // jadi durasi yang dihitung darinya pasti salah — dan entri yang
          // salah itu akan bertabrakan dengan entri sungguhan yang dibuat saat
          // rekamannya berhenti.
          if (kecuali != null && _samaJalur(e.path, kecuali)) continue;

          final nama = e.uri.pathSegments.last;
          if (nama == 'catatan.txt') continue;

          final titik = nama.lastIndexOf('.');
          if (titik <= 0) continue;
          final jenis = nama.substring(titik + 1).toLowerCase();
          final pangkal = nama.substring(0, titik);
          final ukuran = await e.length();
          if (ukuran <= 0) continue;

          if (const [
            'm4a',
            'mp3',
            'wav',
            'aac',
            'ogg',
            'opus',
            'flac',
          ].contains(jenis)) {
            // Durasi diperkirakan dari ukuran, dan itu SENGAJA kasar: berkas
            // ini bisa datang dari perekam mana pun dengan bitrate apa pun.
            // Angka perkiraan yang jelas-jelas perkiraan lebih baik daripada
            // membuka tiap berkas cuma untuk membaca metadatanya.
            c.rekaman.add(
              Rekaman(
                nama: pangkal,
                berkas: e.path,
                durasiMs: (ukuran / 12000 * 1000).round(),
              ),
            );
          } else if (const ['jpg', 'jpeg', 'png', 'webp'].contains(jenis)) {
            c.foto.add(Foto(nama: pangkal, berkas: e.path));
          } else {
            c.lampiran.add(
              Lampiran(nama: nama, berkas: e.path, ukuran: ukuran),
            );
          }
          n++;
        }
        if (n > 0) c.ubahAt = DateTime.now().millisecondsSinceEpoch;
      } catch (_) {
        // Satu blok yang foldernya bermasalah tak boleh membatalkan sisanya.
      }
    }
    if (n > 0) await save(s);
    return n;
  }

  // ─────────────────── nama blok yang kembar ───────────────────
  //
  // Folder blok dinamai dari judulnya, jadi dua blok bernama sama berbagi SATU
  // folder: catatan.txt saling timpa, rekaman yang satu tersapu masuk ke yang
  // lain, dan menghapus salah satunya menghapus berkas keduanya. Sejak 8.3.2
  // nama folder dijamin berbeda di semua jalan yang memberi nama blok.

  /// Dua nama yang menghasilkan kunci sama jatuh ke folder yang sama. Huruf
  /// besar dan kecil disamakan karena penyimpanan luar Android tidak
  /// membedakannya.
  static String _kunciFolder(String nama) => Rekam.bersih(nama).toLowerCase();

  /// [nama] kalau belum dipakai blok lain; kalau sudah, diberi akhiran
  /// " (2)", " (3)", dan seterusnya.
  static String namaBlokUnik(AppState s, String nama, {String? kecualiId}) {
    final dipakai = {
      for (final c in s.catatan)
        if (c.id != kecualiId) _kunciFolder(c.tajuk),
    };
    if (!dipakai.contains(_kunciFolder(nama))) return nama;
    var n = 2;
    while (dipakai.contains(_kunciFolder('$nama ($n)'))) {
      n++;
    }
    return '$nama ($n)';
  }

  /// "Blok N" pertama yang belum dipakai blok mana pun DAN belum punya folder.
  /// Folder sisa ikut diperiksa supaya blok kosong tidak lahir berisi berkas
  /// lama.
  static Future<String> namaBlokBaru(AppState s) async {
    for (var n = s.catatan.length + 1; ; n++) {
      final nama = 'Blok $n';
      if (namaBlokUnik(s, nama) != nama) continue;
      try {
        if (await Directory(await folderCatatan(nama)).exists()) continue;
      } catch (_) {}
      return nama;
    }
  }

  /// Sesudah judul [c] berubah dari yang semula bertajuk [tajukLama]: jamin
  /// namanya tidak kembar, lalu pindahkan folder dan jalur berkasnya.
  ///
  /// Mengembalikan true kalau judulnya diberi akhiran karena kembar.
  static Future<bool> rapikanNamaBlok(
    AppState s,
    Catatan c,
    String tajukLama,
  ) async {
    if (c.tajuk == tajukLama) return false;
    final unik = namaBlokUnik(s, c.tajuk, kecualiId: c.id);
    final kembar = unik != c.tajuk;
    if (kembar) c.judul = unik;

    final dari = await folderCatatan(tajukLama);
    final ke = await folderCatatan(c.tajuk);
    // Folder lama yang juga dipakai blok lain tidak boleh ikut terbawa.
    final dipakaiLain = s.catatan.any(
      (e) => e.id != c.id && _kunciFolder(e.tajuk) == _kunciFolder(tajukLama),
    );
    if (dari != ke && !dipakaiLain && await pindahFolderCatatan(tajukLama, c.tajuk)) {
      // Jalur tiap berkas ikut diperbarui. Kalau tidak, berkasnya ada tapi
      // aplikasi menunjuk tempat yang sudah kosong.
      String geser(String j) =>
          j.startsWith('$dari/') || j.startsWith('$dari\\')
          ? ke + j.substring(dari.length)
          : j;
      for (final r in c.rekaman) {
        r.berkas = geser(r.berkas);
      }
      for (final f in c.foto) {
        f.berkas = geser(f.berkas);
      }
      for (final l in c.lampiran) {
        l.berkas = geser(l.berkas);
      }
    }
    return kembar;
  }

  /// Pisahkan blok yang TERLANJUR berbagi folder (sebelum 8.3.2).
  ///
  /// Blok tertua tetap di foldernya; sisanya diberi nama dan folder sendiri.
  /// Berkas yang tercatat di dua blok dimiliki blok yang mencatatnya lebih
  /// dulu: yang belakangan hanya hasil sapuan folder bersama. Tak ada berkas
  /// yang dihapus; yang gagal dipindah tetap dibuka dari tempat lamanya.
  ///
  /// [kecualiId]: blok yang sedang merekam, berkasnya tidak boleh dipindah.
  static Future<int> pisahkanBlokKembar(
    AppState s, {
    Set<String> kecualiId = const {},
  }) async {
    final grup = <String, List<Catatan>>{};
    for (final c in s.catatan) {
      grup.putIfAbsent(_kunciFolder(c.tajuk), () => []).add(c);
    }
    var n = 0;
    for (final g in grup.values) {
      if (g.length < 2 || g.any((c) => kecualiId.contains(c.id))) continue;
      g.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      void satukanPemilik<T>(
        List<T> Function(Catatan) daftar,
        String Function(T) jalur,
        int Function(T) dibuat,
      ) {
        final pemilik = <String, (Catatan, T)>{};
        for (final c in g) {
          for (final e in [...daftar(c)]) {
            final lama = pemilik[jalur(e)];
            if (lama == null) {
              pemilik[jalur(e)] = (c, e);
            } else if (dibuat(e) < dibuat(lama.$2)) {
              daftar(lama.$1).remove(lama.$2);
              pemilik[jalur(e)] = (c, e);
            } else {
              daftar(c).remove(e);
            }
          }
        }
      }

      satukanPemilik((c) => c.rekaman, (e) => e.berkas, (e) => e.createdAt);
      satukanPemilik((c) => c.foto, (e) => e.berkas, (e) => e.createdAt);
      satukanPemilik((c) => c.lampiran, (e) => e.berkas, (e) => e.createdAt);

      for (final c in g.skip(1)) {
        final dasar = c.tajuk;
        var k = 2;
        var nama = '$dasar ($k)';
        while (namaBlokUnik(s, nama, kecualiId: c.id) != nama ||
            await Directory(await folderCatatan(nama)).exists()) {
          k++;
          nama = '$dasar ($k)';
        }
        c.judul = nama;
        final tujuan = await folderCatatan(nama);

        Future<String> pindah(String jalur) async {
          try {
            final f = File(jalur);
            if (!await f.exists()) return jalur;
            await Directory(tujuan).create(recursive: true);
            final baru = '$tujuan/${jalur.split(RegExp(r'[\\/]')).last}';
            await f.rename(baru);
            return baru;
          } catch (_) {
            return jalur;
          }
        }

        for (final r in c.rekaman) {
          r.berkas = await pindah(r.berkas);
        }
        for (final f in c.foto) {
          f.berkas = await pindah(f.berkas);
        }
        for (final l in c.lampiran) {
          l.berkas = await pindah(l.berkas);
        }
        await tulisCatatanTxt(c);
        n++;
      }
      await tulisCatatanTxt(g.first);
    }
    if (n > 0) await save(s);
    return n;
  }

  /// Hapus permanen semua berkas milik [c]: rekaman, foto, lampiran, dan
  /// catatan.txt, lalu foldernya kalau sudah kosong. Dipakai kedua tombol
  /// hapus (di daftar blok dan di dalam catatan) supaya janjinya sama.
  ///
  /// Berkas yang juga tercatat di blok lain dibiarkan. Berkas asing di folder
  /// itu juga dibiarkan: aplikasi tidak menghapus yang tidak dikenalnya.
  ///
  /// Mengembalikan jumlah berkas yang gagal dihapus.
  static Future<int> hapusBerkasBlok(AppState s, Catatan c) async {
    final lain = [for (final e in s.catatan) if (e.id != c.id) e];
    final dijaga = {
      for (final e in lain) ...[
        ...e.rekaman.map((r) => r.berkas),
        ...e.foto.map((f) => f.berkas),
        ...e.lampiran.map((l) => l.berkas),
      ],
    };
    final folder = await folderCatatan(c.tajuk);
    final berbagi = lain.any(
      (e) => _kunciFolder(e.tajuk) == _kunciFolder(c.tajuk),
    );
    final jalur = {
      ...c.rekaman.map((r) => r.berkas),
      ...c.foto.map((f) => f.berkas),
      ...c.lampiran.map((l) => l.berkas),
      if (!berbagi) '$folder/catatan.txt',
    };
    var gagal = 0;
    for (final j in jalur) {
      if (dijaga.contains(j)) continue;
      try {
        final f = File(j);
        if (await f.exists()) await f.delete();
      } catch (_) {
        gagal++;
      }
    }
    try {
      final d = Directory(folder);
      if (await d.exists() && await d.list().isEmpty) await d.delete();
    } catch (_) {}
    return gagal;
  }

  /// Pindahkan seluruh folder satu blok saat namanya berubah.
  ///
  /// ## Kenapa di Dart, bukan lewat MethodChannel
  ///
  /// Versi pertama memakai `Rekam.pindahBerkas` yang menyeberang ke Kotlin.
  /// Dua kerugiannya nyata:
  ///
  /// 1. **Tak bisa diuji.** Di uji tak ada sisi native, jadi panggilannya
  ///    selalu menjawab false — dan seluruh jalur ganti-nama jadi tak pernah
  ///    tersentuh uji apa pun.
  /// 2. **Gagal diam-diam.** Kalau panggilannya gagal di perangkat, nama blok
  ///    SUDAH terlanjur berubah sementara berkasnya tidak. Akibatnya rekaman
  ///    baru masuk ke folder baru, yang lama tertinggal di folder lama, dan
  ///    tak ada satu pun yang memberi tahu.
  ///
  /// Ini murni operasi berkas lokal — tak ada alasan menyeberang untuk itu.
  ///
  /// Kalau folder tujuannya SUDAH ADA (mengganti nama jadi nama blok lain yang
  /// pernah dipakai), isinya dipindah satu per satu ke sana alih-alih gagal.
  /// Menggabungkan lebih baik daripada menolak: yang menolak menyisakan dua
  /// folder yang sama-sama setengah benar.
  ///
  /// Mengembalikan true kalau ada yang benar-benar dipindah.
  static Future<bool> pindahFolderCatatan(String lama, String baru) async {
    try {
      final a = Directory(await folderCatatan(lama));
      final b = Directory(await folderCatatan(baru));
      if (a.path == b.path) return false;
      if (!await a.exists()) return false;

      if (!await b.exists()) {
        await b.parent.create(recursive: true);
        await a.rename(b.path);
        return true;
      }

      var ada = false;
      await for (final e in a.list()) {
        if (e is! File) continue;
        final nama = e.path.split(RegExp(r'[\\/]')).last;
        await e.rename('${b.path}/$nama');
        ada = true;
      }
      // Folder lama yang sudah kosong ikut dibuang — kalau tidak, folder
      // hampa bertebaran dan yang membukanya lewat file manager mengira
      // isinya hilang.
      try {
        if (await a.list().isEmpty) await a.delete();
      } catch (_) {}
      return ada;
    } catch (_) {
      return false;
    }
  }

  /// Pindahkan berkas dari susunan lama (`Data/Rekaman/` + `Data/Foto/`) ke
  /// satu folder per blok, lalu perbarui jalur yang tersimpan.
  ///
  /// Dijalankan sekali saat aplikasi mulai. Tanpa ini, rekaman dan foto yang
  /// sudah dibuat sebelum 3.6.0 tetap ada di disk tapi aplikasi menunjuk
  /// tempat yang benar — dan itu bentuk kehilangan data yang paling
  /// menjengkelkan: berkasnya utuh, cuma tak bisa ditemukan lagi.
  ///
  /// Berkas yang gagal dipindah TIDAK dibuang dan jalurnya TIDAK diubah — ia
  /// tetap bisa dibuka dari tempat lamanya.
  static Future<bool> migrasiFolderCatatan(AppState s) async {
    var berubah = false;
    for (final c in s.catatan) {
      final tujuan = await folderCatatan(c.tajuk);

      Future<String?> pindah(String jalurLama) async {
        if (!jalurLama.contains('/Data/Rekaman/') &&
            !jalurLama.contains('/Data/Foto/')) {
          return null;
        }
        try {
          final asal = File(jalurLama);
          if (!await asal.exists()) return null;
          final nama = jalurLama.split('/').last;
          await Directory(tujuan).create(recursive: true);
          final baru = '$tujuan/$nama';
          await asal.rename(baru);
          return baru;
        } catch (_) {
          return null;
        }
      }

      for (final r in c.rekaman) {
        final baru = await pindah(r.berkas);
        if (baru != null) {
          r.berkas = baru;
          berubah = true;
        }
      }
      for (final f in c.foto) {
        final baru = await pindah(f.berkas);
        if (baru != null) {
          f.berkas = baru;
          berubah = true;
        }
      }
      if (berubah) await tulisCatatanTxt(c);
    }
    return berubah;
  }

  // ─────────────────────────── state kerja ───────────────────────────

  /// Muat state kerja, lalu isi To Do Block dari foldernya.
  ///
  /// State ber-skema di bawah 2 (sebelum Workspace v2) DIMIGRASIKAN dulu
  /// ([_migrasiWorkspace]). Kalau migrasi gagal, [MigrasiGagal] dilempar
  /// keluar dari sini, SENGAJA tidak ditelan: menelannya lalu mengembalikan
  /// [bawaan] membuat penyimpanan berikutnya menimpa data lama dengan state
  /// kosong. `state.json` lama tetap utuh karena migrasi menulisnya paling
  /// akhir.
  ///
  /// `state.json` yang tidak terbaca sebagai JSON disalin dulu ke
  /// `Data/Arsip-lama/<waktu>/state-rusak.json`, lalu aplikasi mulai dari
  /// [bawaan] seperti sebelumnya: aplikasi yang tak bisa dibuka sama sekali
  /// lebih buruk, dan salinannya memastikan tak ada yang hilang.
  ///
  /// `state.json` yang ADA tapi gagal DIBACA (galat berkas, bukan isi yang
  /// rusak) lain lagi: isinya tidak diketahui, jadi tidak boleh dianggap
  /// "belum ada data". Lihat [_bacaState].
  ///
  /// Berhasil memuat TIDAK melepas penahan sesudah cadangan dipulihkan
  /// ([_menungguMuat]). Memuat cuma menghasilkan state baru; selama state di
  /// memori belum diganti seluruhnya, Catatan dan Settings
  /// sebelum pemulihan masih ada di sana, dan penyimpanan berikutnya menimpa
  /// hasil pemulihan dengannya. Yang melepas penahan hanya
  /// [muatSesudahPulih] (juga lewat [muatUlang]), yang mengganti seluruhnya.
  static Future<AppState> load() async {
    _muatKosong = false;
    return _muat();
  }

  /// Cadangan sudah dipulihkan, tapi state di memori belum diganti
  /// seluruhnya dengan hasilnya. Selama benar, [save] menolak
  /// ([SimpanDitolak]).
  static bool get menungguMuat => _menungguMuat;

  /// Muat ulang SESUDAH cadangan dipulihkan: isi `state.json` hasil
  /// pemulihan menggantikan SELURUH isi [target] ([AppState.gantiIsi]),
  /// Personal dimuat dari setelannya, baru penahan ([_menungguMuat])
  /// dilepas. Satu-satunya jalan yang melepas penahan.
  ///
  /// Gagal memuat ([MigrasiGagal], termasuk [StateTakTerbaca]): dilempar ke
  /// pemanggil, [target] tak disentuh, dan penahan tetap terpasang, jadi
  /// state lama di memori tetap tak bisa disimpan.
  ///
  /// Ikut antrean [save]: tak pernah berjalan bersamaan dengan penyimpanan
  /// atau pemulihan, jadi yang dibaca selalu hasil pemulihan yang sudah
  /// selesai ditulis.
  static Future<AppState> muatSesudahPulih(AppState target) =>
      _antre(() => _gantiSeluruhnya(target));

  static Future<AppState> _gantiSeluruhnya(AppState target) async {
    final s = await load();
    target.gantiIsi(s);
    Personal.fromJson(s.settings.personal);
    _menungguMuat = false;
    return s;
  }

  /// Muat ulang selagi aplikasi berjalan (shell, tiap kali layar dari
  /// sidebar ditutup), digabung ke [target]. Mengembalikan false kalau
  /// [target] tak diubah sama sekali.
  ///
  /// * Pemulihan cadangan menunggu dimuat ([menungguMuat], mis. muat di
  ///   layar Backup gagal): sama persis dengan [muatSesudahPulih], SELURUH
  ///   isi diganti lalu penahan dilepas. Menyalin sebagian saja meninggalkan
  ///   Catatan dan Settings lama di memori.
  /// * Selebihnya hanya block, isi To Do Block, skema, dan
  ///   tanggal yang disalin. Isi To Do Block yang BELUM TERTULIS ke foldernya
  ///   ([IsiTodo.kotor], atau [IsiTodo.galatTulis] dari penulisan yang gagal)
  ///   dan memang menyimpan perubahan ([IsiTodo.adaPerubahan]) dipertahankan
  ///   apa adanya: berkas di disk belum memuat perubahannya, dan menggantinya
  ///   dengan isi berkas menghapus perubahan itu sekaligus peringatannya.
  /// * Block yang kotor TANPA perubahan (berkasnya tidak ada saat muat, atau
  ///   diperbaiki saat muat) dibaca ulang seperti block bersih: isinya cuma
  ///   hasil membaca folder, dan foldernya bisa saja sudah dikembalikan dari
  ///   luar aplikasi. Mempertahankannya membuat penyimpanan berikutnya
  ///   menimpa berkas yang dikembalikan dengan daftar kosong. Kalau hasil
  ///   baca ulangnya masih perlu ditulis, peringatan penulisan yang gagal
  ///   ([IsiTodo.galatTulis]) ikut dibawa.
  /// * Memuat menghasilkan state kosong ([muatKosong]) tanpa pemulihan yang
  ///   menunggu: tak ada yang diubah. Yang di memori satu-satunya salinan
  ///   utuh.
  ///
  /// Ikut antrean [save]: tanda kotor yang diperiksa dan isi berkas yang
  /// dibaca berasal dari saat yang sama, tanpa penyimpanan yang sedang
  /// setengah jalan di antaranya.
  static Future<bool> muatUlang(AppState target) => _antre(() async {
    if (_menungguMuat) {
      await _gantiSeluruhnya(target);
      return true;
    }
    final s = await load();
    if (_muatKosong) return false;
    final todo = {...s.todo};
    target.todo.forEach((id, isi) {
      if (!isi.kotor && isi.galatTulis == null) return;
      if (isi.adaPerubahan) {
        todo[id] = isi;
        return;
      }
      final baru = todo[id];
      if (isi.galatTulis != null && baru != null && baru.kotor && !baru.rusak) {
        baru.galatTulis = isi.galatTulis;
      }
    });
    target
      ..blocks = s.blocks
      ..skemaWorkspace = s.skemaWorkspace
      ..tanggal = s.tanggal;
    target.todo
      ..clear()
      ..addAll(todo);
    return true;
  });

  /// Jalankan [kerja] di [_antreanSimpan], sesudah semua yang sudah antre.
  static Future<T> _antre<T>(Future<T> Function() kerja) {
    final hasil = _antreanSimpan.then((_) => kerja());
    _antreanSimpan = hasil.then<void>((_) {}, onError: (_) {});
    return hasil;
  }

  /// [load] terakhir menghasilkan state kosong [bawaan], bukan isi
  /// `state.json`: berkasnya tidak ada, kosong, atau isinya tak terbaca.
  ///
  /// Saat aplikasi dibuka itu wajar (pemasangan baru). Tapi untuk muat ULANG
  /// selagi aplikasi berjalan ([muatUlang]), state di memori justru
  /// satu-satunya salinan yang utuh: menggantinya dengan state kosong lalu
  /// menyimpannya menghapus semuanya.
  static bool get muatKosong => _muatKosong;
  static bool _muatKosong = false;

  /// Isi `state.json`, atau null kalau berkasnya memang belum ada.
  ///
  /// Berkas yang ada tapi gagal dibaca dicoba sekali lagi, lalu
  /// [StateTakTerbaca] dilempar. Menganggapnya "belum ada data" berarti
  /// aplikasi mulai dari [bawaan] dan penyimpanan pertama menimpa berkas
  /// aslinya, termasuk state lama yang belum sempat dimigrasikan dan belum
  /// disalin ke arsip. Dengan melempar, tak ada yang ditulis sama sekali, dan
  /// percobaan berikutnya yang berhasil membaca menjalankan semuanya dari
  /// awal (migrasi tetap menyalin berkas asli lebih dulu).
  static Future<List<int>?> _bacaState() async {
    Object? galat;
    for (var coba = 1; coba <= 2; coba++) {
      try {
        final f = await _stateFile();
        if (!await f.exists()) return null;
        return await bacaBerkasState(f);
      } catch (e) {
        galat = e;
        if (coba == 1) {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
      }
    }
    throw StateTakTerbaca(galat!);
  }

  static Future<AppState> _muat() async {
    // Sehat hanya kalau SELURUH jalur di bawah sampai ke ujung dengan state
    // yang diurai dari isi `state.json`. Gagal di mana pun (termasuk melempar)
    // meninggalkannya false.
    _penyimpananSehat = false;
    final raw = await _bacaState();
    if (raw == null || utf8.decode(raw, allowMalformed: true).trim().isEmpty) {
      _muatKosong = true;
      final s = bawaan();
      await muatTodo(s);
      return s;
    }

    Map<String, dynamic> j;
    try {
      j = Map<String, dynamic>.from(jsonDecode(utf8.decode(raw)) as Map);
    } catch (_) {
      await _arsipkanStateRusak(raw);
      _muatKosong = true;
      final s = bawaan();
      await muatTodo(s);
      return s;
    }

    if (skemaDari(j['skemaWorkspace']) < 2) {
      j = await _migrasiWorkspace(raw, j);
    }

    final AppState s;
    try {
      s = AppState.fromJson(j);
    } catch (_) {
      await _arsipkanStateRusak(raw);
      _muatKosong = true;
      final b = bawaan();
      await muatTodo(b);
      return b;
    }
    await muatTodo(s);
    _penyimpananSehat = true;
    return s;
  }

  /// Isi [AppState.todo] dari `Data/Todo/<folder>/` tiap To Do Block di
  /// state, aktif maupun arsip, lalu [rapikanSemua].
  ///
  /// * Folder atau salah satu berkas tidak ada: dianggap daftar kosong dan
  ///   ditandai kotor, jadi berkasnya dibuat di penyimpanan berikutnya. Tanda
  ///   kotor ini BUKAN perubahan pemakai: [IsiTodo.isiFolder] dicatat sama
  ///   dengan isinya, jadi [muatUlang] tetap membaca ulang foldernya.
  /// * Berkas ada tapi tak terbaca (JSON tak sah, bentuk salah, atau SATU
  ///   butir saja yang kunci wajibnya rusak): block itu [IsiTodo.rusak],
  ///   kosong di memori, dan foldernya TIDAK PERNAH ditulis. Ketat per
  ///   berkas, supaya tak ada baris yang hilang diam-diam.
  /// * Folder di `Data/Todo/` tanpa block di state diabaikan, tak pernah
  ///   dihapus. Berkas `.tmp` diabaikan.
  static Future<void> muatTodo(AppState s) async {
    final akar = (await _dir()).path;
    s.todo.clear();
    for (final b in s.blocks) {
      if (b.type != BlockType.todo || s.todo.containsKey(b.id)) continue;
      final isi = IsiTodo.kosong(b.id);
      s.todo[b.id] = isi;
      final d = _jalurTodo(akar, b.id);
      try {
        final fb = File('$d/belum.json');
        if (await fb.exists()) {
          isi.task.addAll(IsiTodo.taskDariBerkas(await fb.readAsString()));
        } else {
          isi.kotor = true;
        }
        final fs = File('$d/selesai.json');
        if (await fs.exists()) {
          isi.entri.addAll(IsiTodo.entriDariBerkas(await fs.readAsString()));
        } else {
          isi.kotor = true;
        }
      } catch (e) {
        isi
          ..task.clear()
          ..entri.clear()
          ..rusak = true
          ..kotor = false
          ..galat = e is FormatException ? e.message : '$e';
      }
      _readmeTertulis.remove(b.id);
      try {
        final r = File('$d/README.txt');
        if (await r.exists()) _readmeTertulis[b.id] = await r.readAsString();
      } catch (_) {}
    }
    rapikanSemua(s);
    // Sesudah perbaikan: isi di memori sekarang persis hasil membaca folder,
    // termasuk block yang kotor karena berkasnya tidak ada atau diperbaiki.
    for (final isi in s.todo.values) {
      if (!isi.rusak) isi.isiFolder = isi.teksBerkas();
    }
  }

  /// Teks README terakhir yang ditulis atau dibaca, per id block. README
  /// hanya ditulis ulang kalau teksnya berubah (nama atau status block).
  static final Map<String, String> _readmeTertulis = {};

  /// Dipasang `Sinkron`: ada yang berubah, jadi web perlu menyusul.
  static void Function()? sesudahSimpan;

  /// Semua penyimpanan antre di sini, satu per satu. Dua penyimpanan yang
  /// berjalan bersamaan akan menulis berkas `.tmp` yang sama.
  static Future<void> _antreanSimpan = Future<void>.value();

  /// Cadangan baru saja dipulihkan dan state di memori belum diganti
  /// seluruhnya dari disk. Selama ini benar, [save] MENOLAK ([SimpanDitolak]):
  /// state di memori masih milik keadaan sebelum pemulihan, dan menyimpannya
  /// menimpa hasil pemulihan dengan data lama. Dilepas HANYA oleh
  /// [muatSesudahPulih] (juga lewat [muatUlang]) yang berhasil, bukan oleh
  /// [load] biasa.
  static bool _menungguMuat = false;

  /// Simpan seluruh state: berkas To Do Block yang berubah dulu, README yang
  /// berubah, lalu `state.json` PALING AKHIR.
  ///
  /// Penyimpanan diserialkan ([_antreanSimpan]). Folder data ditentukan saat
  /// dipanggil, bukan saat gilirannya tiba.
  ///
  /// Satu To Do Block yang foldernya gagal ditulis TIDAK menghentikan
  /// penyimpanan: block itu tetap ditandai kotor (dicoba lagi di penyimpanan
  /// berikutnya) dan galatnya dicatat di [IsiTodo.galatTulis] supaya tampil
  /// di kartunya, sedangkan block lain dan `state.json` tetap ditulis.
  /// `state.json` tak bergantung pada berkas task, jadi tak ada alasan
  /// transaksi atau Catatan ikut tidak tersimpan. Galat `state.json` sendiri
  /// tetap dilempar ke pemanggil.
  static Future<void> save(AppState s) {
    final akar = _dir();
    final kerja = _antreanSimpan.then((_) => _simpan(s, akar));
    sesudahSimpan?.call();
    _antreanSimpan = kerja.catchError((_) {});
    return kerja;
  }

  static Future<void> _simpan(AppState s, Future<Directory> folder) async {
    // Diperiksa saat GILIRANNYA tiba, bukan saat dipanggil: penyimpanan yang
    // mengantre di belakang pemulihan cadangan juga membawa state lama.
    if (_menungguMuat) throw const SimpanDitolak();
    final akar = (await folder).path;
    // State skema lama (mis. cadangan lama yang sedang dipulihkan) belum
    // punya To Do Block per folder: menulis folder untuknya cuma menghasilkan
    // folder kosong yang nanti digeser migrasi.
    if (s.skemaWorkspace >= 2) {
      final todo = s.blocks.where((b) => b.type == BlockType.todo).toList();
      for (final b in todo) {
        final isi = s.todo.putIfAbsent(
          b.id,
          () => IsiTodo.kosong(b.id)..kotor = true,
        );
        if (isi.rusak || !isi.kotor) continue;
        // Isi diambil dan tanda kotor dilepas SEKALIGUS, sebelum jeda async
        // pertama: perubahan yang datang selagi berkas ditulis menandai
        // kotor lagi dan ikut penyimpanan berikutnya, tidak tertelan.
        final belum = teksBerkasTodo(isi.belumJson());
        final selesai = teksBerkasTodo(isi.selesaiJson());
        final belumDulu = isi.belumDulu;
        isi
          ..kotor = false
          ..belumDulu = false;
        try {
          final d = Directory(_jalurTodo(akar, b.id));
          await d.create(recursive: true);
          final fb = File('${d.path}/belum.json');
          final fs = File('${d.path}/selesai.json');
          // Yang MENAMBAH informasi ditulis dulu (lihat IsiTodo.belumDulu).
          if (belumDulu) {
            await _tulisLewatTmp(fb, belum);
            await _tulisLewatTmp(fs, selesai);
          } else {
            await _tulisLewatTmp(fs, selesai);
            await _tulisLewatTmp(fb, belum);
          }
          // Yang baru ditulis, bukan isi memori sekarang: perubahan yang
          // datang selagi menulis belum ada di folder.
          isi
            ..galatTulis = null
            ..isiFolder = (belum, selesai);
        } catch (e) {
          // Hanya block ini yang tertahan. Urutan tulis di atas menjamin
          // berkas yang sempat tertulis tak pernah menghilangkan task.
          if (!isi.kotor) isi.belumDulu = belumDulu;
          isi
            ..kotor = true
            ..galatTulis = '$e';
        }
      }
      for (final b in todo) {
        final isi = s.todo[b.id];
        if (isi == null || isi.rusak) continue;
        final teks = readmeTodo(b);
        if (_readmeTertulis[b.id] == teks) continue;
        // README cuma penjelas folder untuk file manager, seperti
        // catatan.txt. Gagal menulisnya tak boleh menahan penyimpanan; ia
        // tak dicatat sebagai tertulis, jadi dicoba lagi lain kali.
        try {
          final d = Directory(_jalurTodo(akar, b.id));
          await d.create(recursive: true);
          await _tulisLewatTmp(File('${d.path}/README.txt'), teks);
          _readmeTertulis[b.id] = teks;
        } catch (_) {}
      }
    }
    // state.json paling akhir: kalau aplikasi mati sebelum sampai sini,
    // state lama tetap utuh dan berkas Todo yang sudah tertulis dirapikan
    // saat muat berikutnya.
    await _tulisLewatTmp(File('$akar/state.json'), jsonEncode(s.toJson()));
  }

  /// Tulis [isi] ke [f] lewat `<nama>.tmp` lalu ganti nama.
  ///
  /// flush: isinya harus sudah sampai ke disk SEBELUM namanya diganti. Tanpa
  /// itu, listrik yang padam tepat sesudah rename bisa meninggalkan berkas
  /// kosong bernama sah: untuk snapshot, berkas kosong itu ikut dianggap
  /// "hari yang sudah dibekukan".
  static Future<void> _tulisLewatTmp(File f, String isi) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(isi, flush: true);
    await tmp.rename(f.path);
  }

  /// [_tulisLewatTmp] untuk byte mentah (salinan yang harus identik).
  static Future<void> _tulisByteLewatTmp(File f, List<int> isi) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(isi, flush: true);
    await tmp.rename(f.path);
  }

  /// Buat folder arsip baru `Data/Arsip-lama/<YYYY-MM-DD HH.mm.ss><akhiran>`.
  /// Yang sudah ada tak pernah dipakai ulang: namanya diberi ` (2)`, ` (3)`.
  /// [akhiran] membedakan arsip menurut sebabnya, misalnya `-reset-financial`.
  static Future<({Directory folder, String cap})> _folderArsipBaru(
    String akar,
    DateTime kini, {
    String akhiran = '',
  }) async {
    final cap = capArsip(kini);
    final induk = '$akar/Data/Arsip-lama';
    var d = Directory('$induk/$cap$akhiran');
    for (var n = 2; await d.exists(); n++) {
      d = Directory('$induk/$cap$akhiran ($n)');
    }
    await d.create(recursive: true);
    return (folder: d, cap: cap);
  }

  /// Salin `state.json` yang tak terbaca ke arsip. Gagal diabaikan: ini
  /// tambahan pengaman, bukan syarat aplikasi bisa dibuka.
  static Future<void> _arsipkanStateRusak(List<int> raw) async {
    try {
      final a = await _folderArsipBaru((await _dir()).path, DateTime.now());
      await _tulisByteLewatTmp(File('${a.folder.path}/state-rusak.json'), raw);
      await _tulisLewatTmp(
        File('${a.folder.path}/README.txt'),
        readmeStateRusak(a.cap),
      );
    } catch (_) {}
  }

  /// Pembaruan data ke Workspace v2, SEKALI per state (penanda
  /// `skemaWorkspace: 2`). Isi barunya dihitung [migrasikan] (murni); di
  /// sini hanya urutan tulis yang aman:
  ///
  /// 1. folder arsip baru `Data/Arsip-lama/<waktu>`;
  /// 2. `state-sebelum-migrasi.json` = `state.json` lama, byte demi byte;
  /// 3. `pool-lama.json`, `blocks-lama.json`, `README.txt` arsip;
  /// 4. tiap To Do Block: folder `Data/Todo/<folder>` yang sudah ada
  ///    DIPINDAH ke `todo-tergeser/` arsip (tak pernah ditimpa), lalu
  ///    `selesai.json`, `belum.json`, `README.txt` ditulis baru;
  /// 5. `state.json` baru PALING AKHIR.
  ///
  /// Gagal di mana pun: [MigrasiGagal], dan `state.json` lama utuh. Sisa
  /// setengah jadi dibiarkan; percobaan berikutnya membuat folder arsip baru
  /// dan menggeser folder Todo sisa ke sana. Tidak ada yang dihapus.
  static Future<Map<String, dynamic>> _migrasiWorkspace(
    List<int> raw,
    Map<String, dynamic> j,
  ) async {
    try {
      final kini = DateTime.now();
      final hasil = migrasikan(j, kini: kini.millisecondsSinceEpoch);
      // Dibentuk SEBELUM menulis apa pun: state yang tak bisa dibaca model
      // gagal di sini, saat disk belum tersentuh.
      final baru = AppState.fromJson(hasil.state);
      final teksState = jsonEncode(baru.toJson());
      final blok = {for (final b in baru.blocks) b.id: b};

      final akar = (await _dir()).path;
      final a = await _folderArsipBaru(akar, kini);
      await _tulisByteLewatTmp(
        File('${a.folder.path}/state-sebelum-migrasi.json'),
        raw,
      );
      const rapi = JsonEncoder.withIndent('  ');
      await _tulisLewatTmp(
        File('${a.folder.path}/pool-lama.json'),
        rapi.convert(hasil.poolLama),
      );
      await _tulisLewatTmp(
        File('${a.folder.path}/blocks-lama.json'),
        rapi.convert(hasil.blocksLama),
      );
      var tergeser = false;
      for (final isi in hasil.todo) {
        if (await Directory(_jalurTodo(akar, isi.blockId)).exists()) {
          tergeser = true;
        }
      }
      await _tulisLewatTmp(
        File('${a.folder.path}/README.txt'),
        readmeArsip(a.cap, tergeser: tergeser),
      );

      for (final isi in hasil.todo) {
        final d = Directory(_jalurTodo(akar, isi.blockId));
        if (await d.exists()) {
          final ke = Directory('${a.folder.path}/todo-tergeser');
          await ke.create(recursive: true);
          await d.rename('${ke.path}/${idFolder(isi.blockId)}');
        }
        await d.create(recursive: true);
        await _tulisLewatTmp(
          File('${d.path}/selesai.json'),
          teksBerkasTodo(isi.selesaiJson()),
        );
        await _tulisLewatTmp(
          File('${d.path}/belum.json'),
          teksBerkasTodo(isi.belumJson()),
        );
        final b = blok[isi.blockId];
        if (b != null) {
          await _tulisLewatTmp(File('${d.path}/README.txt'), readmeTodo(b));
        }
      }

      await _tulisLewatTmp(File('$akar/state.json'), teksState);
      return Map<String, dynamic>.from(jsonDecode(teksState) as Map);
    } catch (e) {
      throw MigrasiGagal(e);
    }
  }

  /// Tulis snapshot [tanggal] dari berkas cadangan yang sedang dipulihkan.
  ///
  /// SATU-SATUNYA jalan yang boleh menulis ulang snapshot yang sudah ada, dan
  /// hanya sesudah pemakai menyetujui "Ganti seluruhnya" di layar Backup:
  /// memulihkan memang mengganti seluruh isi aplikasi dengan isi cadangan.
  /// Next Day tak pernah menimpa (lihat [nextDay]). Ditulis lewat berkas
  /// sementara seperti snapshot lain, jadi pemulihan yang terputus tak
  /// meninggalkan snapshot setengah jadi.
  static Future<void> pulihkanSnapshot(String tanggal, Object? isi) async {
    await _tulisLewatTmp(
      await snapshotFile(tanggal),
      const JsonEncoder.withIndent('  ').convert(isi),
    );
  }

  // ─────────────────────────── cadangan ───────────────────────────

  /// Isi MENTAH berkas To Do semua To Do Block di [s] (aktif maupun arsip),
  /// untuk paket cadangan: `{blockId: {"belum.json": teks, "selesai.json":
  /// teks}}`.
  ///
  /// Teks apa adanya, bukan dibaca lalu ditulis ulang: berkas yang tak
  /// terbaca (block rusak) pun ikut terbawa utuh, jadi memulihkannya tak
  /// menghilangkan satu baris pun. Berkas yang tidak ada dilewati.
  static Future<Map<String, Map<String, String>>> bacaTodoMentah(
    AppState s,
  ) async {
    final akar = (await _dir()).path;
    final out = <String, Map<String, String>>{};
    for (final b in s.blocks) {
      if (b.type != BlockType.todo || out.containsKey(b.id)) continue;
      final isi = <String, String>{};
      for (final nama in const ['belum.json', 'selesai.json']) {
        final f = File('${_jalurTodo(akar, b.id)}/$nama');
        if (await f.exists()) isi[nama] = await f.readAsString();
      }
      if (isi.isNotEmpty) out[b.id] = isi;
    }
    return out;
  }

  /// Berkas yang boleh ada di `Data/Koleksi/` (jalur relatif), dipakai ekspor
  /// DAN pemulihan: dua berkas di akar (`meta.json`, `tampilan.json`) dan dua
  /// berkas per daftar buatan. Selain ini diabaikan, jadi cadangan yang
  /// disunting tangan tak bisa menulis ke tempat lain.
  static final _jalurKoleksi = RegExp(
    r'^(meta\.json|tampilan\.json|[A-Za-z0-9_-]{1,64}/(koleksi\.json|isi\.txt))$',
  );

  /// Tiga berkas isi bawaan (Quote, FYI, Self Affirmation) di akar data,
  /// bersebelahan dengan `state.json`. Namanya tidak boleh berubah.
  static const berkasBawaan = ['quote.txt', 'fyi.txt', 'afirmasi.txt'];

  /// Isi MENTAH semua koleksi untuk paket cadangan: `berkas` = semua berkas di
  /// `Data/Koleksi/` (daftar buatan, warna, pengingat, tampilan Workspace),
  /// `bawaan` = Quote, FYI, dan Self Affirmation.
  ///
  /// Teks apa adanya, seperti [bacaTodoMentah]: yang dibawa cadangan adalah
  /// berkasnya, bukan tafsiran aplikasi atas berkas itu, jadi menambah
  /// kunci baru di berkas koleksi tak menuntut perubahan di sini. Kunci
  /// diurutkan supaya dua ekspor dari data yang sama menghasilkan paket yang
  /// sama.
  static Future<({Map<String, String> berkas, Map<String, String> bawaan})>
  bacaKoleksiMentah() async {
    final akar = (await _dir()).path;
    final mentah = <String, String>{};
    final d = Directory('$akar/Data/Koleksi');
    if (await d.exists()) {
      await for (final e in d.list(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        final rel = e.path.substring(d.path.length + 1).replaceAll('\\', '/');
        if (!_jalurKoleksi.hasMatch(rel)) continue;
        try {
          mentah[rel] = await e.readAsString();
        } catch (_) {
          // Berkas yang tak terbaca dilewati: cadangan koleksi tak boleh
          // menggagalkan cadangan seluruh aplikasi.
        }
      }
    }
    final bawaan = <String, String>{};
    for (final nama in berkasBawaan) {
      final f = File('$akar/$nama');
      try {
        if (await f.exists()) bawaan[nama] = await f.readAsString();
      } catch (_) {}
    }
    return (
      berkas: {for (final k in mentah.keys.toList()..sort()) k: mentah[k]!},
      bawaan: bawaan,
    );
  }

  /// Bagian `koleksi` paket cadangan, dibersihkan. null = paket tidak
  /// membawanya (cadangan lama), dan koleksi di HP tidak disentuh sama sekali.
  static ({Map<String, String> berkas, Map<String, String> bawaan})?
  _koleksiDariPaket(Object? p) {
    if (p is! Map) return null;
    final b = p['berkas'];
    final w = p['bawaan'];
    return (
      berkas: {
        if (b is Map)
          for (final e in b.entries)
            if (e.key is String &&
                e.value is String &&
                _jalurKoleksi.hasMatch(e.key as String))
              e.key as String: e.value as String,
      },
      bawaan: {
        if (w is Map)
          for (final nama in berkasBawaan)
            if (w[nama] is String) nama: w[nama] as String,
      },
    );
  }

  /// Ganti koleksi di HP dengan isi cadangan: `Data/Koleksi` digeser ke
  /// `koleksi-sebelum-pulih/` di folder arsip, tiga berkas bawaan disalin ke
  /// `bawaan-sebelum-pulih/`, baru yang dari cadangan ditulis. Tidak ada yang
  /// dihapus.
  ///
  /// Mengembalikan fungsi pengembali (dipanggil bila langkah berikutnya,
  /// `state.json`, gagal). Gagal di tengah jalan: semuanya dikembalikan di
  /// sini juga, lalu galatnya dilempar.
  static Future<Future<void> Function()> _pulihkanKoleksi(
    String akar,
    ({Map<String, String> berkas, Map<String, String> bawaan}) k,
    Future<Directory> Function() folderArsip,
  ) async {
    final langkah = <Future<void> Function()>[];
    Future<void> urung() async {
      for (final f in langkah.reversed) {
        try {
          await f();
        } catch (_) {}
      }
    }

    try {
      final dir = Directory('$akar/Data/Koleksi');
      if (await dir.exists()) {
        final lama = Directory(
          '${(await folderArsip()).path}/koleksi-sebelum-pulih',
        );
        await dir.rename(lama.path);
        langkah.add(() async {
          if (await dir.exists()) {
            await dir.rename(
              '${(await folderArsip()).path}/koleksi-dari-cadangan',
            );
          }
          await lama.rename(dir.path);
        });
      } else {
        langkah.add(() async {
          if (await dir.exists()) {
            await dir.rename(
              '${(await folderArsip()).path}/koleksi-dari-cadangan',
            );
          }
        });
      }
      for (final e in k.berkas.entries) {
        final f = File('${dir.path}/${e.key}');
        await f.parent.create(recursive: true);
        await _tulisLewatTmp(f, e.value);
      }

      for (final nama in berkasBawaan) {
        final f = File('$akar/$nama');
        final ada = await f.exists();
        final baru = k.bawaan[nama];
        if (!ada && baru == null) continue;
        final simpanan = File(
          '${(await folderArsip()).path}/bawaan-sebelum-pulih/$nama',
        );
        if (ada) {
          await simpanan.parent.create(recursive: true);
          await f.copy(simpanan.path);
        }
        langkah.add(() async {
          if (ada) {
            await simpanan.copy(f.path);
          } else if (await f.exists()) {
            final d = Directory(
              '${(await folderArsip()).path}/bawaan-dari-cadangan',
            );
            await d.create(recursive: true);
            await f.rename('${d.path}/$nama');
          }
        });
        if (baru != null) {
          await _tulisLewatTmp(f, baru);
        } else {
          // Cadangan tidak punya berkas ini: yang di HP sudah tersimpan di
          // arsip, jadi tidak dibiarkan menempel pada isi cadangan.
          await f.delete();
        }
      }
    } catch (_) {
      await urung();
      rethrow;
    }
    return urung;
  }

  /// Pulihkan seluruh isi aplikasi dari paket cadangan [j], sesudah pemakai
  /// memilih "Ganti seluruhnya" di layar Backup: `state.json`, berkas To Do,
  /// dan snapshot harian. Pemanggil lalu memuat ulang lewat
  /// [muatSesudahPulih]; sampai itu berhasil [save] menolak ([SimpanDitolak]),
  /// karena state di memori masih milik keadaan sebelum pemulihan.
  ///
  /// Ikut antrean [save], jadi tak pernah berjalan bersamaan dengan
  /// penyimpanan.
  ///
  /// 0. Paket DIPERIKSA dulu, sebelum disk tersentuh: state yang tak bisa
  ///    dibaca model (paket lama: tak bisa dimigrasikan) dan nama snapshot
  ///    yang bukan tanggal ditolak tanpa mengubah apa pun.
  /// 1. Yang ada di HP disimpan ke `Data/Arsip-lama/<waktu>/`, tak pernah
  ///    ditimpa atau dihapus: `state.json` sekarang disalin byte demi byte
  ///    ke `state-sebelum-pulih.json`, snapshot yang akan diganti isi lain ke
  ///    `snapshot-sebelum-pulih/`, dan folder `Data/Todo` digeser utuh ke
  ///    `todo-sebelum-pulih/`.
  /// 2. Snapshot cadangan ditulis, lalu (paket skema 2) tiap
  ///    `todo/<id>/belum.json` dan `selesai.json` dari teks paketnya, apa
  ///    adanya.
  /// 3. `state.json` = `state` paket, MENTAH, paling akhir. Tidak lewat
  ///    [AppState.fromJson]: cadangan lama (versi 1) masih membawa Pool dan
  ///    block jenis lama, dan model sekarang tak lagi membacanya. Lewat
  ///    model, Pool hilang sebelum sempat dimigrasikan. Ditulis mentah,
  ///    [load] berikutnya memigrasikannya seperti `state.json` lama mana pun.
  ///
  /// Gagal di langkah 2 atau 3: semuanya dikembalikan ([_batalkanPulih]).
  /// `Data/Todo` lama kembali ke tempatnya, snapshot kembali ke isi lamanya,
  /// dan `state.json` lama tak pernah tersentuh karena ditulis terakhir.
  /// Bagian cadangan yang sempat tertulis disingkirkan ke arsip, tidak
  /// dihapus.
  ///
  /// Paket yang membawa kunci `koleksi` (cadangan sejak Koleksi+) juga
  /// menggantikan `Data/Koleksi` dan tiga berkas bawaan (lihat
  /// [_pulihkanKoleksi]), di langkah 2 sesudah To Do. Paket tanpa kunci itu
  /// (cadangan lama) membiarkan koleksi di HP apa adanya.
  ///
  /// Mengembalikan jumlah block di paket (mentah, sebelum migrasi apa pun),
  /// jumlah snapshot di paket, dan jumlah daftar buatan di paket, untuk
  /// ringkasan di layar.
  static Future<({int blocks, int snapshot, int koleksi})> pulihkanCadangan(
    Map<String, dynamic> j,
  ) {
    final akar = _dir();
    final kerja = _antreanSimpan.then((_) => _pulihkan(j, akar));
    _antreanSimpan = kerja.then<void>((_) {}, onError: (_) {});
    return kerja;
  }

  static Future<({int blocks, int snapshot, int koleksi})> _pulihkan(
    Map<String, dynamic> j,
    Future<Directory> folder,
  ) async {
    // ── 0. periksa paket ──
    final mentah = j['state'];
    if (mentah is! Map) throw 'Berkas cadangan ini tidak berisi data aplikasi.';
    final String teksState;
    final Map<String, dynamic> state;
    try {
      teksState = jsonEncode(mentah);
      state = Map<String, dynamic>.from(jsonDecode(teksState) as Map);
      // Salinan sendiri: migrasikan tak boleh menyentuh yang akan ditulis.
      final uji = Map<String, dynamic>.from(jsonDecode(teksState) as Map);
      if (skemaDari(uji['skemaWorkspace']) >= 2) {
        AppState.fromJson(uji);
      } else {
        AppState.fromJson(
          migrasikan(uji, kini: DateTime.now().millisecondsSinceEpoch).state,
        );
      }
    } catch (e) {
      throw 'Isi berkas cadangan ini tidak bisa dibaca aplikasi, jadi tidak '
          'ada yang diubah. Rincian: $e';
    }
    final snapshot = <String, String>{};
    final paketSnapshot = j['snapshot'];
    if (paketSnapshot is Map) {
      for (final e in paketSnapshot.entries) {
        final t = e.key;
        if (t is! String || !tanggalSah(t)) {
          throw 'Berkas cadangan ini berisi snapshot bernama "$t", yang bukan '
              'tanggal, jadi tidak ada yang diubah.';
        }
        snapshot[t] = const JsonEncoder.withIndent('  ').convert(e.value);
      }
    }
    final paketTodo = j['todo'];
    final todoBaru = <String, Map<String, String>>{
      if (skemaDari(state['skemaWorkspace']) >= 2 && paketTodo is Map)
        for (final e in paketTodo.entries)
          if (e.key is String && (e.key as String).isNotEmpty && e.value is Map)
            e.key as String: {
              for (final nama in const ['selesai.json', 'belum.json'])
                if ((e.value as Map)[nama] is String)
                  nama: (e.value as Map)[nama] as String,
            },
    };
    final koleksiBaru = _koleksiDariPaket(j['koleksi']);

    // ── 1. simpan yang ada di HP ke arsip ──
    final akar = (await folder).path;
    final kini = DateTime.now();
    Directory? arsip;
    Future<Directory> folderArsip() async {
      if (arsip != null) return arsip!;
      final a = await _folderArsipBaru(akar, kini);
      await _tulisLewatTmp(
        File('${a.folder.path}/README.txt'),
        readmeSebelumPulih(a.cap),
      );
      return arsip = a.folder;
    }

    final fState = File('$akar/state.json');
    if (await fState.exists()) {
      await _tulisByteLewatTmp(
        File('${(await folderArsip()).path}/state-sebelum-pulih.json'),
        await fState.readAsBytes(),
      );
    }

    final todo = Directory('$akar/Data/Todo');
    final snapshotDitulis = <(File, List<int>?)>[];
    Directory? todoLama;
    var todoDitulis = false;
    Future<void> Function()? urungKoleksi;
    try {
      // ── 2. isi cadangan ──
      for (final t in snapshot.keys.toList()..sort()) {
        final teks = snapshot[t]!;
        final f = await snapshotFile(t);
        List<int>? lama;
        if (await f.exists()) {
          lama = await f.readAsBytes();
          // Isinya sudah sama: tak ada yang diganti, tak ada yang perlu
          // diarsipkan.
          if (utf8.decode(lama, allowMalformed: true) == teks) continue;
          final d = Directory(
            '${(await folderArsip()).path}/snapshot-sebelum-pulih',
          );
          await d.create(recursive: true);
          await _tulisByteLewatTmp(File('${d.path}/$t.json'), lama);
        }
        snapshotDitulis.add((f, lama));
        await _tulisLewatTmp(f, teks);
      }

      if (await todo.exists()) {
        final ke = Directory(
          '${(await folderArsip()).path}/todo-sebelum-pulih',
        );
        await todo.rename(ke.path);
        todoLama = ke;
      }
      for (final e in todoBaru.entries) {
        todoDitulis = true;
        final d = Directory(_jalurTodo(akar, e.key));
        await d.create(recursive: true);
        // Urutan yang sama dengan [save]: selesai.json dulu.
        for (final f in e.value.entries) {
          await _tulisLewatTmp(File('${d.path}/${f.key}'), f.value);
        }
      }

      // Koleksi: hanya kalau paketnya membawanya. Sesudah To Do dan sebelum
      // state.json, supaya state.json tetap yang paling akhir.
      if (koleksiBaru != null) {
        urungKoleksi = await _pulihkanKoleksi(akar, koleksiBaru, folderArsip);
      }

      // ── 3. state.json paling akhir ──
      await _tulisLewatTmp(fState, teksState);
    } catch (_) {
      await _batalkanPulih(
        akar: akar,
        folderArsip: folderArsip,
        snapshotDitulis: snapshotDitulis,
        todoLama: todoLama,
        todoDitulis: todoDitulis,
      );
      if (urungKoleksi != null) {
        try {
          await urungKoleksi();
        } catch (_) {}
      }
      rethrow;
    }

    _readmeTertulis.clear();
    _menungguMuat = true;
    final blocks = state['blocks'];
    return (
      blocks: blocks is List ? blocks.length : 0,
      snapshot: snapshot.length,
      koleksi: koleksiBaru == null
          ? 0
          : koleksiBaru.berkas.keys.where((k) => k.endsWith('/koleksi.json')).length,
    );
  }

  /// Kembalikan HP ke keadaan sebelum [pulihkanCadangan] yang gagal di
  /// tengah jalan. Tiap langkah berdiri sendiri: satu yang gagal tak
  /// menghentikan yang lain. Tidak ada yang dihapus; bagian cadangan yang
  /// sempat tertulis disingkirkan ke folder arsip.
  static Future<void> _batalkanPulih({
    required String akar,
    required Future<Directory> Function() folderArsip,
    required List<(File, List<int>?)> snapshotDitulis,
    required Directory? todoLama,
    required bool todoDitulis,
  }) async {
    final todo = Directory('$akar/Data/Todo');
    if (todoDitulis || todoLama != null) {
      try {
        if (await todo.exists()) {
          await todo.rename('${(await folderArsip()).path}/todo-dari-cadangan');
        }
      } catch (_) {}
    }
    if (todoLama != null) {
      try {
        await todoLama.rename(todo.path);
      } catch (_) {}
    }
    for (final (f, lama) in snapshotDitulis.reversed) {
      try {
        if (lama != null) {
          await _tulisByteLewatTmp(f, lama);
        } else if (await f.exists()) {
          final d = Directory(
            '${(await folderArsip()).path}/snapshot-dari-cadangan',
          );
          await d.create(recursive: true);
          await f.rename('${d.path}/${f.uri.pathSegments.last}');
        }
      } catch (_) {}
    }
  }

  // ─────────────────────── pemangkasan 8.0.0 ───────────────────────

  /// Hapus data milik fitur yang dibuang di 8.0.0: Workspace (To Do Block
  /// dan snapshot harian), Koleksi (daftar buatan, Quote, FYI, Self
  /// Affirmation, tampilan, alarm), dan Sholat. Keputusan Hadi, 21 Nov 2026:
  /// "hapus saat update".
  ///
  /// Catatan TIDAK disentuh: `Data/Catatan`, isi `state.catatan`, dan
  /// `Data/Arsip-lama` dibiarkan. Aman dijalankan tiap kali aplikasi dibuka:
  /// yang sudah tak ada dilewati. Mengembalikan true kalau [s] berubah dan
  /// perlu disimpan.
  static Future<bool> pangkasFiturLama(AppState s) async {
    final akar = (await _dir()).path;
    Future<void> hapus(FileSystemEntity e) async {
      try {
        if (await e.exists()) await e.delete(recursive: true);
      } catch (_) {}
    }

    await hapus(Directory('$akar/Data/Todo'));
    await hapus(Directory('$akar/Data/Koleksi'));
    for (final n in berkasBawaan) {
      await hapus(File('$akar/$n'));
    }
    // Snapshot harian: Data/<tahun>/<bulan>/<tanggal>.json.
    final data = Directory('$akar/Data');
    if (await data.exists()) {
      try {
        await for (final e in data.list()) {
          final nama = e.uri.pathSegments.where((x) => x.isNotEmpty).last;
          if (e is Directory && RegExp(r'^\d{4}$').hasMatch(nama)) {
            await hapus(e);
          }
        }
      } catch (_) {}
    }

    var berubah = false;
    if (s.blocks.isNotEmpty || s.todo.isNotEmpty) {
      s.blocks.clear();
      s.todo.clear();
      berubah = true;
    }
    final st = s.settings;
    if (st.sholatLokasi.isNotEmpty ||
        st.sholatAlarm.isNotEmpty ||
        st.sholatNada.isNotEmpty) {
      st.sholatLokasi.clear();
      st.sholatAlarm.clear();
      st.sholatNada = '';
      st.sholatNadaNama = '';
      st.sholatIngatMenit = 0;
      berubah = true;
    }
    return berubah;
  }

  // ─────────────────────────── ringkasan hari ───────────────────────────

  /// Ringkasan hari ini untuk kepala Workspace.
  ///
  /// * Selesai hari ini = entri `selesai` (bukan yang dihapus) di SEMUA To
  ///   Do Block, aktif maupun arsip, yang harinya hari ini. Dihitung dari
  ///   KAPAN dikerjakan, bukan dari block mana yang sedang tampil.
  /// * Terbuka = task terbuka di To Do Block aktif yang berkasnya terbaca.
  static RingkasHari hitungHariIni(AppState s) {
    var selesai = 0;
    for (final b in s.blocks) {
      if (b.type != BlockType.todo) continue;
      selesai += s.todo[b.id]?.selesaiPada(s.tanggal) ?? 0;
    }
    var terbuka = 0;
    for (final b in s.todoAktif) {
      final isi = s.todo[b.id];
      if (isi == null || isi.rusak) continue;
      terbuka += isi.terbuka.length;
    }
    return RingkasHari(selesai: selesai, terbuka: terbuka);
  }

  // ─────────────────────────── histori ───────────────────────────

  static Future<Map<String, dynamic>?> bacaSnapshot(String tanggal) async {
    try {
      final f = await snapshotFile(tanggal);
      if (!await f.exists()) return null;
      return Map<String, dynamic>.from(jsonDecode(await f.readAsString()));
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> daftarTanggal() async {
    final out = <String>[];
    try {
      final d = Directory(await lokasiData());
      if (!await d.exists()) return out;
      await for (final e in d.list(recursive: true)) {
        if (e is File && e.path.endsWith('.json')) {
          final nama = e.uri.pathSegments.last.replaceAll('.json', '');
          if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(nama)) out.add(nama);
        }
      }
    } catch (_) {}
    out.sort();
    return out;
  }

  // ─────────────────────────── pindah task antar block ───────────────────────────

  /// Pindahkan task [taskId] ke To Do Block [keBlockId], dalam DUA fase yang
  /// ditulis ke disk satu per satu.
  ///
  /// 1. MENAMBAH: salinan task (bertanda [PindahTanda]) disisipkan di block
  ///    tujuan di memori lalu disimpan. Penyimpanan ini hanya menyentuh
  ///    folder tujuan, karena block asal belum berubah.
  /// 2. MENGURANGI: hanya kalau fase 1 benar-benar sampai ke folder, task
  ///    dibuang dari block asal lalu disimpan lagi.
  ///
  /// Aplikasi mati di antara keduanya: task ada di dua block di disk, dan
  /// `rapikanSemua` memilih salinan ber-tanda di tujuan lalu membuang yang
  /// tertinggal. Tidak ada keadaan tanpa task. Riwayat penyelesaian TIDAK
  /// dipindah; ia tertinggal di `selesai.json` block asal.
  ///
  /// Fase 1 gagal ditulis ([HasilPindah.gagalTulis]): salinan dibuang lagi dari
  /// memori, task tetap di block asal, dan fase 2 tidak dijalankan.
  /// [SimpanDitolak] dilempar ulang sesudah salinan dibuang.
  static Future<HasilPindah> pindahTask(
    AppState s,
    String taskId,
    String keBlockId, {
    int? at,
  }) async {
    final tolak = periksaPindah(s, taskId, keBlockId);
    if (tolak != null) return tolak;
    final asalId = blockPemilikTask(s, taskId)!.id;
    final isiAsal = s.isiTodo(asalId);
    final isiTujuan = s.isiTodo(keBlockId);
    final aslinya = isiAsal.cari(taskId)!;
    final sidik = sidikTask(aslinya);

    final salinan = sisipkanPindahan(s, taskId, keBlockId, at: at)!;

    // Salinan dibuang lagi dari memori. Block tujuan tetap kotor: kalau
    // salinannya sempat sampai ke folder, penyimpanan berikutnya
    // menimpanya dengan isi memori yang tanpa salinan.
    void gulungBalik() {
      isiTujuan.task.remove(salinan);
      isiTujuan.kotor = true;
    }

    try {
      await save(s);
    } on SimpanDitolak {
      gulungBalik();
      rethrow;
    } catch (_) {
      gulungBalik();
      return HasilPindah.gagalTulis;
    }
    if (isiTujuan.galatTulis != null) {
      gulungBalik();
      return HasilPindah.gagalTulis;
    }

    // Selagi fase 1 menulis, task asal bisa saja disentuh (dicentang,
    // dihapus, diganti teksnya). Melepasnya sekarang akan menghidupkan lagi
    // kondisi lamanya lewat salinan di tujuan, jadi pindahan dibatalkan.
    if (!identical(isiAsal.cari(taskId), aslinya) ||
        sidikTask(aslinya) != sidik ||
        !lepaskanDariAsal(s, taskId, asalId)) {
      gulungBalik();
      await save(s);
      return HasilPindah.berubahDiTengah;
    }

    await save(s);
    return HasilPindah.berhasil;
  }

  // ─────────────────────────── Reset ───────────────────────────

  /// Kembalikan SATU jenis data ke keadaan awal: [JenisReset.workspace] atau
  /// [JenisReset.catatan].
  ///
  /// Tidak ada yang dihapus keras. Urutannya (arsip dulu, state belakangan,
  /// folder paling akhir):
  ///
  /// 1. Folder arsip `Data/Arsip-lama/<waktu>-reset-<jenis>`.
  /// 2. `state.json` disalin byte demi byte ke `state-sebelum-reset.json`,
  ///    lalu berkas isi jenis itu dan `README.txt`. Galat di langkah 1 atau 2
  ///    dilempar dan tak ada yang berubah (memori maupun disk).
  /// 3. Memori dikosongkan dan `state.json` disimpan. Gagal menyimpan:
  ///    memori dikembalikan dari salinan yang diambil sebelum diubah, galat
  ///    dilempar.
  /// 4. Folder datanya (`Data/Todo` atau `Data/Catatan`) dipindahkan ke
  ///    arsip. Gagal memindah TIDAK melempar: hasilnya `lengkap: false`, dan
  ///    foldernya tetap di tempatnya (tak lagi dipakai aplikasi, tak hilang).
  ///
  /// Mati di antara 3 dan 4 meninggalkan state yang sudah bersih dan folder
  /// lama yang tak terpakai; salinan state dan berkas isinya sudah ada di
  /// arsip. Urutan ini sengaja bukan "pindahkan folder dulu": itu bisa
  /// meninggalkan block yang masih terdaftar padahal foldernya sudah pergi.
  ///
  /// Satu jenis tidak menyentuh jenis lain. Snapshot harian lama tidak
  /// disentuh.
  ///
  /// Seluruhnya berjalan DI DALAM [_antreanSimpan] sebagai satu pekerjaan:
  /// tak ada penyimpanan lain yang menyelinap di antara salinan `state.json`
  /// dan penulisan state yang baru. Karena itu langkah 3 memakai [_simpan],
  /// bukan [save] (yang akan menunggu dirinya sendiri).
  ///
  /// [ResetDitolak] untuk Reset Catatan selagi merekam. [SimpanDitolak] bila
  /// cadangan baru dipulihkan dan state belum dimuat ulang.
  static Future<HasilReset> reset(AppState s, JenisReset j, {DateTime? kini}) {
    final waktu = kini ?? DateTime.now();
    return _antre(() => _reset(s, j, waktu));
  }

  // ── bersihkan file lama ──

  /// Folder sisa versi lama: file harian (`Data/<tahun>/`, dulu ditulis Next
  /// Day) dan seluruh `Data/Arsip-lama`. `Data/Todo`, `Data/Catatan`, dan
  /// `state.json` tidak pernah termasuk.
  static Future<List<Directory>> _folderFileLama() async {
    final data = Directory(await lokasiData());
    final out = <Directory>[];
    if (!await data.exists()) return out;
    await for (final e in data.list(followLinks: false)) {
      if (e is! Directory) continue;
      final nama = e.path.split(RegExp(r'[\\/]')).last;
      if (nama == 'Arsip-lama' || RegExp(r'^\d{4}$').hasMatch(nama)) {
        out.add(e);
      }
    }
    return out;
  }

  static Future<({int file, int byte})> _ukurFolder(Directory d) async {
    var file = 0, byte = 0;
    if (!await d.exists()) return (file: 0, byte: 0);
    try {
      await for (final e in d.list(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        file++;
        try {
          byte += await e.length();
        } catch (_) {}
      }
    } catch (_) {}
    return (file: file, byte: byte);
  }

  /// Berapa file lama yang akan dibersihkan [bersihkanFileLama]. Hanya
  /// membaca.
  static Future<RingkasFileLama> hitungFileLama() async {
    var file = 0, byte = 0;
    for (final d in await _folderFileLama()) {
      final r = await _ukurFolder(d);
      file += r.file;
      byte += r.byte;
    }
    return RingkasFileLama(file: file, byte: byte);
  }

  /// Hapus PERMANEN semua file lama ([_folderFileLama]). Tidak diarsipkan:
  /// `Data/Arsip-lama` sendiri yang dibersihkan. Berjalan di dalam
  /// [_antreanSimpan], jadi tak bertabrakan dengan penyimpanan. Satu folder
  /// yang gagal dihapus tidak menghentikan yang lain; file yang tersisa
  /// dihitung di [RingkasFileLama.gagal].
  ///
  /// [SimpanDitolak] bila cadangan baru dipulihkan dan state belum dimuat
  /// ulang.
  static Future<RingkasFileLama> bersihkanFileLama() =>
      _antre(_bersihkanFileLama);

  static Future<RingkasFileLama> _bersihkanFileLama() async {
    if (_menungguMuat) throw const SimpanDitolak();
    var file = 0, byte = 0, gagal = 0;
    for (final d in await _folderFileLama()) {
      final sebelum = await _ukurFolder(d);
      try {
        await d.delete(recursive: true);
        file += sebelum.file;
        byte += sebelum.byte;
      } catch (_) {
        final sisa = await _ukurFolder(d);
        file += sebelum.file - sisa.file;
        byte += sebelum.byte - sisa.byte;
        gagal += sisa.file;
      }
    }
    return RingkasFileLama(file: file, byte: byte, gagal: gagal);
  }

  static Future<HasilReset> _reset(
    AppState s,
    JenisReset j,
    DateTime kini,
  ) async {
    if (_menungguMuat) throw const SimpanDitolak();
    if (j == JenisReset.catatan && await Rekam.jalan()) {
      throw const ResetDitolak('Hentikan rekaman yang sedang berjalan dulu.');
    }

    final akar = (await _dir()).path;
    final a = await _folderArsipBaru(akar, kini, akhiran: '-reset-${j.kode}');

    // Salinan byte demi byte dari berkas di disk. Belum ada berkasnya (data
    // belum pernah disimpan) berarti memori satu-satunya sumber, dan itulah
    // yang disalin.
    final stateFile = File('$akar/state.json');
    final List<int> mentah = await stateFile.exists()
        ? await stateFile.readAsBytes()
        : utf8.encode(jsonEncode(s.toJson()));
    await _tulisByteLewatTmp(
      File('${a.folder.path}/state-sebelum-reset.json'),
      mentah,
    );
    final (namaBerkas, isi) = switch (j) {
      JenisReset.workspace => (
        'blocks-lama.json',
        bentukBlocksLama(s, kini: kini),
      ),
      JenisReset.catatan => (
        'catatan-lama.json',
        bentukCatatanLama(s, kini: kini),
      ),
    };
    await _tulisLewatTmp(
      File('${a.folder.path}/$namaBerkas'),
      const JsonEncoder.withIndent('  ').convert(isi),
    );
    await _tulisLewatTmp(
      File('${a.folder.path}/README.txt'),
      readmeReset(a.cap, j),
    );

    final kembalikan = switch (j) {
      JenisReset.workspace => _kosongkanWorkspace(s),
      JenisReset.catatan => _kosongkanCatatan(s),
    };
    try {
      await _simpan(s, _dir());
    } catch (_) {
      kembalikan();
      rethrow;
    }
    if (j == JenisReset.catatan) await hapusTandaRekam();

    var lengkap = true;
    final folderData = switch (j) {
      JenisReset.workspace => ('$akar/Data/Todo', '${a.folder.path}/Todo'),
      JenisReset.catatan => ('$akar/Data/Catatan', '${a.folder.path}/Catatan'),
    };
    try {
      final d = Directory(folderData.$1);
      if (await d.exists()) await pindahFolderReset(d, folderData.$2);
    } catch (_) {
      lengkap = false;
    }
    return HasilReset(
      namaFolderArsip: a.folder.path.split(RegExp(r'[\\/]')).last,
      lengkap: lengkap,
    );
  }

  /// Reset Workspace: buang SEMUA To Do Block (aktif dan arsip) dari state
  /// beserta isinya di memori. Isi tugasnya tinggal di `Data/Todo` dan ikut
  /// dipindahkan ke arsip oleh [_reset].
  static void Function() _kosongkanWorkspace(AppState s) {
    final blocks = List<Block>.of(s.blocks);
    final todo = Map<String, IsiTodo>.of(s.todo);
    final readme = Map<String, String>.of(_readmeTertulis);
    s.blocks.removeWhere((b) => b.type == BlockType.todo);
    s.todo.clear();
    _readmeTertulis.clear();
    return () {
      s.blocks
        ..clear()
        ..addAll(blocks);
      s.todo
        ..clear()
        ..addAll(todo);
      _readmeTertulis
        ..clear()
        ..addAll(readme);
    };
  }

  /// Reset Catatan: kosongkan daftar blok Catatan di memori. Berkas
  /// rekaman, foto, dan lampirannya tinggal di `Data/Catatan` dan ikut
  /// dipindahkan ke arsip oleh [_reset].
  static void Function() _kosongkanCatatan(AppState s) {
    final sebelum = List<Catatan>.of(s.catatan);
    s.catatan.clear();
    return () => s.catatan
      ..clear()
      ..addAll(sebelum);
  }

  // ─────────────────────────── isi bawaan ───────────────────────────

  /// Workspace pertama kali dibuka: KOSONG.
  ///
  /// Sengaja tanpa contoh block apa pun. Isi bawaan selalu jadi beban — ia
  /// harus dibaca, dinilai, lalu dihapus satu per satu sebelum orang bisa
  /// mulai menyusun miliknya sendiri, dan sepanjang itu aplikasi terasa seperti
  /// milik orang lain. Layar kosong sudah menjelaskan dirinya lewat tanda
  /// To Do Block dan tombol + Block di halaman utama.
  static AppState bawaan() => AppState(tanggal: tanggalKunci(DateTime.now()));
}

/// Ringkasan hari ini: berapa task selesai dan berapa yang masih terbuka.
class RingkasHari {
  final int selesai;
  final int terbuka;

  const RingkasHari({required this.selesai, required this.terbuka});

  int get total => selesai + terbuka;
}

/// Pembaruan data Workspace v2 belum berhasil (lihat `Store.load`).
///
/// Dilempar KELUAR dari `Store.load`, tak pernah ditelan: saat galat ini
/// ada, `state.json` lama masih utuh, dan satu-satunya cara merusaknya
/// adalah menyimpan state lain di atasnya. Pemanggil cukup menjelaskan dan
/// menawarkan coba lagi, tanpa menyimpan apa pun.
class MigrasiGagal implements Exception {
  final Object sebab;
  const MigrasiGagal(this.sebab);

  /// Judul penjelasan untuk pemakai.
  String get judul => 'Pembaruan data Workspace belum berhasil';

  @override
  String toString() => 'Pembaruan data Workspace gagal: $sebab';
}

/// `state.json` ADA tapi gagal dibaca, juga sesudah dicoba sekali lagi
/// (lihat `Store.load`).
///
/// Turunan [MigrasiGagal] dengan sengaja: setiap tempat yang sudah menahan
/// diri saat migrasi gagal (layar galat di `main.dart` tanpa penyimpanan apa
/// pun, `_muatUlang` di shell yang mempertahankan state di memori) harus
/// menahan diri dengan cara yang sama di sini. Isi berkasnya tidak
/// diketahui, jadi satu-satunya yang aman adalah tidak menulis apa pun.
class StateTakTerbaca extends MigrasiGagal {
  const StateTakTerbaca(super.sebab);

  @override
  String get judul => 'Data aplikasi belum bisa dibaca';

  @override
  String toString() => 'state.json ada tapi tidak bisa dibaca: $sebab';
}

/// `Store.save` menolak karena cadangan baru saja dipulihkan dan state di
/// memori belum dimuat ulang. Menyimpannya berarti menimpa hasil pemulihan
/// dengan data sebelum pemulihan.
class SimpanDitolak implements Exception {
  const SimpanDitolak();

  @override
  String toString() =>
      'Cadangan baru saja dipulihkan, jadi data lama yang masih tampil tidak '
      'disimpan supaya tidak menimpanya. Tutup aplikasi lalu buka lagi.';
}

/// Kabar sesudah [Store.sapuCatatanHilang] mengeluarkan [n] blok Catatan.
/// Satu kalimat untuk pembukaan aplikasi dan untuk halaman Catatan.
String teksCatatanDiarsip(int n) =>
    '$n catatan dipindahkan ke arsip karena foldernya tidak ada.';

/// Jumlah file lama: yang akan dibersihkan ([Store.hitungFileLama]) atau
/// yang sudah dihapus ([Store.bersihkanFileLama]).
class RingkasFileLama {
  final int file;
  final int byte;

  /// File yang gagal dihapus. Selalu 0 untuk hasil hitung.
  final int gagal;

  const RingkasFileLama({
    required this.file,
    required this.byte,
    this.gagal = 0,
  });

  bool get kosong => file == 0;
}

/// Reset ditolak sebelum menyentuh apa pun, dengan alasan yang bisa langsung
/// ditampilkan.
class ResetDitolak implements Exception {
  final String pesan;
  const ResetDitolak(this.pesan);

  @override
  String toString() => pesan;
}

/// Hasil [Store.reset] yang berhasil mengosongkan state.
class HasilReset {
  /// Nama folder arsip di `Data/Arsip-lama`.
  final String namaFolderArsip;

  /// False bila folder datanya (`Data/Todo` atau `Data/Catatan`) gagal
  /// dipindahkan ke arsip. State sudah bersih; foldernya masih di tempatnya.
  final bool lengkap;

  const HasilReset({required this.namaFolderArsip, required this.lengkap});
}

extension _First<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
