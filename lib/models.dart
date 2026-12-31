/// Model data inti.
///
/// ATURAN YANG MENGIKAT SELURUH FILE INI (keputusan 2026-08-04, tetap berlaku):
///
/// TIDAK ADA YANG DIHAPUS — hanya diarsipkan. Setiap block punya `createdAt`
/// dan `archivedAt`; menghapus block berarti mengisi `archivedAt`, bukan
/// membuang barisnya. Task yang dihapus pindah ke riwayat blocknya, dan data
/// lama yang dicabut dipindah ke `Data/Arsip-lama`, tidak dibuang.
///
/// WORKSPACE V2 (skema 2): task To Do tidak tinggal di sini. Isinya milik
/// tiap To Do Block, di folder `Data/Todo/<folder>/`, dan kelasnya ada di
/// `todo.dart`. Yang tetap di `state.json` hanya daftar block-nya.
///
/// Scheduled Block, placement, Timeline berjam, dan Pool sudah dicabut.
/// Datanya dipindah migrasi ke `Data/Arsip-lama` (`migrasi_workspace.dart`,
/// yang membaca bentuk lamanya sendiri dari JSON mentah). Kunci lama yang
/// masih tersisa di sebuah block tidak dibuang: [Block.lain] membawanya
/// apa adanya.
library;

import 'dart:math';

import 'todo.dart';

enum BlockType { checklist, note, hybrid, schedule, todo, financial }

extension BlockTypeX on BlockType {
  String get id => name;
  String get label => switch (this) {
    BlockType.checklist => 'Checklist',
    BlockType.note => 'Note',
    BlockType.hybrid => 'Hybrid',
    BlockType.schedule => 'Schedule',
    BlockType.todo => 'To Do',
    BlockType.financial => 'Financial',
  };
  String get deskripsi => switch (this) {
    BlockType.checklist => 'Daftar centang sederhana: selesai atau belum',
    BlockType.note => 'Teks bebas, tanpa status',
    BlockType.hybrid => 'Checklist + jurnal + mood, rating, tag',
    BlockType.schedule => 'Jadwal berjam, sekali atau berulang, mis. gym',
    BlockType.todo => 'Daftar task sendiri, satu folder per block',
    BlockType.financial => 'Masuk, keluar, dan saldo berjalan',
  };
}

/// Jenis block yang bisa DIBUAT dari "+ Block" dan yang ditampilkan meja
/// kosong: hanya To Do Block (Workspace v2). Keenam [BlockType] tetap ada
/// supaya data lama terbaca; block jenis lain dipindah migrasi ke
/// `Data/Arsip-lama`, dan block Financial dibuang saat dimuat.
///
/// Tinggal di sini, bukan di workspace.dart, supaya tutorial dan About ikut
/// membaca daftar yang sama tanpa mengimpor halaman lain. Angka yang disalin
/// tangan ke teks sudah dua kali basi di aplikasi ini.
const jenisBlockBaru = [BlockType.todo];

String _id() {
  final r = Random();
  return '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'
      '${r.nextInt(1 << 20).toRadixString(36)}';
}

int _now() => DateTime.now().millisecondsSinceEpoch;

const hariUrut = [
  'senin',
  'selasa',
  'rabu',
  'kamis',
  'jumat',
  'sabtu',
  'minggu',
];
const hariLabel = {
  'senin': 'Senin',
  'selasa': 'Selasa',
  'rabu': 'Rabu',
  'kamis': 'Kamis',
  'jumat': 'Jumat',
  'sabtu': 'Sabtu',
  'minggu': 'Minggu',
};

/// Tiga huruf, untuk keping hari dan penanda kecil (pengingat task).
const hariPendek = {
  'senin': 'Sen',
  'selasa': 'Sel',
  'rabu': 'Rab',
  'kamis': 'Kam',
  'jumat': 'Jum',
  'sabtu': 'Sab',
  'minggu': 'Min',
};

String kunciHari(DateTime d) => hariUrut[d.weekday - 1];

/// Menit sejak 00:00 sebagai jam "08.30". 1440 ditulis "24.00".
String teksJam(int menit) {
  final m = menit.clamp(0, 1440);
  return '${(m ~/ 60).toString().padLeft(2, '0')}.'
      '${(m % 60).toString().padLeft(2, '0')}';
}

/// Satu block di `state.json`.
///
/// Yang hidup hanya To Do Block (daftar task-nya tinggal di folder sendiri,
/// lihat todo.dart). [BlockType] tetap punya enam nilai supaya data lama
/// terbaca; block Financial dibuang saat dimuat ([AppState.fromJson]).
class Block {
  final String id;
  BlockType type;
  String name;
  int order;
  final int createdAt;
  int? archivedAt;

  /// Pengingat jam-harian untuk To Do Block ini, atau null kalau tak ada.
  /// Berbunyi hanya selama block masih punya task terbuka (lihat
  /// `IngatTugas.daftar`). Ditulis ke berkas hanya bila bukan null, dan
  /// dibaca lunak: bentuk yang salah dianggap tidak ada.
  IngatTodo? ingat;

  /// Kunci berkas yang tidak dikenal versi ini, dibaca lalu ditulis balik
  /// apa adanya di ekor [toJson]. Jaring pengaman: block yang ditulis versi
  /// lain, atau kunci lama yang sudah dicabut dari model (`items`,
  /// `poolIds`, `days`, `penempatan`, `centang`, hasil jadwal, dan lainnya),
  /// tidak hilang hanya karena dimuat lalu disimpan di sini.
  final Map<String, dynamic> lain;

  Block({
    String? id,
    required this.type,
    required this.name,
    this.order = 0,
    int? createdAt,
    this.archivedAt,
    this.ingat,
    Map<String, dynamic>? lain,
  }) : id = id ?? _id(),
       createdAt = createdAt ?? _now(),
       lain = lain == null ? {} : Map.of(lain);

  bool get aktif => archivedAt == null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.id,
    'name': name,
    'order': order,
    'createdAt': createdAt,
    if (archivedAt != null) 'archivedAt': archivedAt,
    if (ingat != null) 'ingat': ingat!.toJson(),
    ...lain,
  };

  /// Kunci berkas yang dibaca [Block.fromJson]. Sisanya masuk [lain].
  static const _kunciDikenal = {
    'id',
    'type',
    'name',
    'order',
    'createdAt',
    'archivedAt',
    'ingat',
  };

  factory Block.fromJson(Map<String, dynamic> j) => Block(
    id: j['id'] as String?,
    type: BlockType.values.firstWhere(
      (t) => t.id == j['type'],
      orElse: () => BlockType.checklist,
    ),
    name: (j['name'] ?? '') as String,
    order: (j['order'] as num?)?.toInt() ?? 0,
    createdAt: (j['createdAt'] as num?)?.toInt(),
    archivedAt: (j['archivedAt'] as num?)?.toInt(),
    ingat: IngatTodo.dariJson(j['ingat']),
    lain: {
      for (final e in j.entries)
        if (!_kunciDikenal.contains(e.key)) e.key: e.value,
    },
  );
}

/// Satu rekaman suara di dalam sebuah blok catatan.
///
/// ## Yang disimpan JALUR BERKASNYA, bukan isinya
///
/// Audio kuliah 90 menit berukuran puluhan megabyte. Menaruhnya di
/// `state.json` — yang dibaca utuh tiap aplikasi dibuka dan ditulis ulang tiap
/// satu centang berubah — akan membuat aplikasi melambat sebanding dengan
/// banyaknya rekaman, dan cadangan JSON-nya berhenti bisa dibuka manusia.
///
/// Berkasnya duduk di `Data/Rekaman/<nama blok>/`, satu folder per blok. Itu
/// bukan kerapian belaka: seluruh gunanya blok di halaman Catatan adalah agar
/// rekaman tiap mata kuliah bisa diambil keluar sebagai satu folder utuh,
/// tanpa perlu memilah berdasarkan nama berkas.
class Rekaman {
  final String id;

  /// Nama yang ditampilkan DAN nama berkasnya (tanpa ekstensi).
  /// Bentuknya `<nama blok> - YYYY-MM-DD HH.mm.ss`.
  String nama;

  /// Jalur lengkap ke berkas audio.
  ///
  /// Lengkap, bukan relatif: folder data aplikasi bisa berbeda antar
  /// pemasangan (penyimpanan luar vs internal), dan jalur relatif yang
  /// diselesaikan terhadap folder yang salah menghasilkan rekaman yang
  /// "hilang" padahal berkasnya ada.
  String berkas;

  int durasiMs;
  final int createdAt;

  Rekaman({
    String? id,
    required this.nama,
    required this.berkas,
    this.durasiMs = 0,
    int? createdAt,
  }) : id = id ?? _id(),
       createdAt = createdAt ?? _now();

  /// Durasi terbaca manusia — `7:04`, atau `1:12:40` kalau lewat sejam.
  String get durasi {
    final d = durasiMs ~/ 1000;
    final j = d ~/ 3600, m = (d % 3600) ~/ 60, dt = d % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = dt.toString().padLeft(2, '0');
    return j > 0 ? '$j:$mm:$ss' : '$m:$ss';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'nama': nama,
    'berkas': berkas,
    'durasiMs': durasiMs,
    'createdAt': createdAt,
  };

  factory Rekaman.fromJson(Map<String, dynamic> j) => Rekaman(
    id: j['id'] as String?,
    nama: (j['nama'] ?? '') as String,
    berkas: (j['berkas'] ?? '') as String,
    durasiMs: (j['durasiMs'] as num?)?.toInt() ?? 0,
    createdAt: (j['createdAt'] as num?)?.toInt(),
  );
}

/// Satu foto di dalam sebuah blok catatan.
///
/// Bersaudara dengan [Rekaman] dan menyimpan hal yang sama: JALUR berkasnya,
/// bukan isinya. Alasannya bahkan lebih kuat di sini — foto papan tulis dari
/// kamera HP berukuran 2–5 MB, dan menaruhnya sebagai base64 di `state.json`
/// akan membuat berkas yang dibaca utuh tiap aplikasi dibuka membengkak
/// puluhan megabyte dalam sepekan kuliah.
///
/// Berkasnya duduk di `Data/Foto/<nama blok>/`, satu folder per blok — sama
/// seperti rekaman, dan dengan alasan yang sama: agar bisa diambil keluar
/// sebagai satu folder utuh per mata kuliah.
class Foto {
  final String id;

  /// Nama tampil DAN nama berkas (tanpa ekstensi):
  /// `<nama blok> - YYYY-MM-DD HH.mm.ss`.
  String nama;

  /// Jalur lengkap ke berkas gambar.
  String berkas;

  /// Keterangan singkat. Boleh kosong — memaksa memberi judul tiap jepretan
  /// membuat orang berhenti memotret.
  String keterangan;

  final int createdAt;

  Foto({
    String? id,
    required this.nama,
    required this.berkas,
    this.keterangan = '',
    int? createdAt,
  }) : id = id ?? _id(),
       createdAt = createdAt ?? _now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'nama': nama,
    'berkas': berkas,
    if (keterangan.isNotEmpty) 'keterangan': keterangan,
    'createdAt': createdAt,
  };

  factory Foto.fromJson(Map<String, dynamic> j) => Foto(
    id: j['id'] as String?,
    nama: (j['nama'] ?? '') as String,
    berkas: (j['berkas'] ?? '') as String,
    keterangan: (j['keterangan'] ?? '') as String,
    createdAt: (j['createdAt'] as num?)?.toInt(),
  );
}

/// Satu berkas dokumen yang dititipkan ke sebuah blok catatan.
///
/// PDF, DOCX, PPT, XLS — bahan dari dosen yang dibagikan lewat WhatsApp.
///
/// Aplikasi ini **tak pernah membaca isinya**. Ia cuma menyimpan berkasnya di
/// folder blok yang tepat lalu menyerahkannya ke aplikasi lain saat dibuka.
/// Itu batas yang disengaja: pembaca PDF yang layak sudah ada di HP mana pun,
/// dan menirunya seadanya cuma menghasilkan pembaca yang lebih buruk.
class Lampiran {
  final String id;

  /// Nama berkasnya, LENGKAP dengan ekstensi — beda dari [Rekaman] dan [Foto]
  /// yang ekstensinya dibuang. Di sini ekstensi itu justru informasi utama:
  /// `.pdf` dan `.pptx` memberi tahu apa yang akan terjadi kalau ditekan.
  String nama;

  /// Jalur lengkap ke berkasnya.
  String berkas;

  /// Ukuran dalam byte, dicatat saat disimpan.
  ///
  /// Disimpan, bukan dibaca ulang dari disk tiap kali digambar: daftar blok
  /// bisa memuat belasan lampiran, dan menanyakan ukuran ke sistem berkas
  /// belasan kali tiap bingkai membuat gulirannya tersendat.
  int ukuran;

  final int createdAt;

  Lampiran({
    String? id,
    required this.nama,
    required this.berkas,
    this.ukuran = 0,
    int? createdAt,
  }) : id = id ?? _id(),
       createdAt = createdAt ?? _now();

  /// Ekstensi huruf kecil tanpa titik, atau kosong.
  String get jenis {
    final i = nama.lastIndexOf('.');
    return i <= 0 ? '' : nama.substring(i + 1).toLowerCase();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'nama': nama,
    'berkas': berkas,
    'ukuran': ukuran,
    'createdAt': createdAt,
  };

  factory Lampiran.fromJson(Map<String, dynamic> j) => Lampiran(
    id: j['id'] as String?,
    nama: (j['nama'] ?? '') as String,
    berkas: (j['berkas'] ?? '') as String,
    ukuran: (j['ukuran'] as num?)?.toInt() ?? 0,
    createdAt: (j['createdAt'] as num?)?.toInt(),
  );
}

/// Satu catatan bebas — dan sekaligus satu pita hitungan.
///
/// Bentuknya cuma teks, tanpa kolom angka tersendiri. Itu disengaja: begitu
/// nominal disimpan di kolom terpisah, catatannya berubah jadi formulir, dan
/// orang berhenti menulis kalimat di dalamnya. Angkanya dibaca dari teks saat
/// ditampilkan, bukan diminta di muka. Lihat [Hitung].
class Catatan {
  final String id;
  String judul;
  String isi;
  final int createdAt;
  int ubahAt;

  /// Menyematkan catatan ke puncak daftar. Tak ada urutan yang bisa digeser
  /// manual — catatan bertambah terus, dan daftar yang harus dirapikan sendiri
  /// pada akhirnya tak pernah dirapikan.
  bool semat;

  /// Rekaman suara milik blok ini.
  ///
  /// Milik BLOK, bukan milik satu daftar besar bersama. Itu inti bentuk
  /// halaman Catatan: satu blok = satu mata kuliah, dan rekamannya tak pernah
  /// tercampur dengan blok lain — di layar maupun di folder.
  List<Rekaman> rekaman;

  /// Foto milik blok ini — papan tulis, slide, halaman buku.
  List<Foto> foto;

  /// Dokumen yang dititipkan ke blok ini — PDF, DOCX, PPT dari dosen.
  List<Lampiran> lampiran;

  Catatan({
    String? id,
    this.judul = '',
    this.isi = '',
    int? createdAt,
    int? ubahAt,
    this.semat = false,
    List<Rekaman>? rekaman,
    List<Foto>? foto,
    List<Lampiran>? lampiran,
  }) : id = id ?? _id(),
       createdAt = createdAt ?? _now(),
       ubahAt = ubahAt ?? _now(),
       rekaman = rekaman == null ? [] : List.of(rekaman),
       foto = foto == null ? [] : List.of(foto),
       lampiran = lampiran == null ? [] : List.of(lampiran);

  /// Judul yang bisa ditampilkan: judul yang ditulis, atau baris pertama isinya.
  String get tajuk {
    if (judul.trim().isNotEmpty) return judul.trim();
    final baris = isi
        .split('\n')
        .map((e) => e.trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');
    return baris.isEmpty ? 'Tanpa judul' : baris;
  }

  /// Kosong = tak ada judul, tak ada isi, DAN tak ada rekaman.
  ///
  /// Rekaman ikut dihitung karena blok yang cuma berisi rekaman itu wajar —
  /// merekam kuliah dulu, menulis catatannya belakangan (atau tak sama
  /// sekali). Tanpa syarat ini, blok begitu akan terhapus sendiri sebagai
  /// "kosong" beserta seluruh rekamannya.
  bool get kosong =>
      judul.trim().isEmpty &&
      isi.trim().isEmpty &&
      rekaman.isEmpty &&
      foto.isEmpty &&
      lampiran.isEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'judul': judul,
    'isi': isi,
    'createdAt': createdAt,
    'ubahAt': ubahAt,
    if (semat) 'semat': true,
    if (rekaman.isNotEmpty) 'rekaman': rekaman.map((e) => e.toJson()).toList(),
    if (foto.isNotEmpty) 'foto': foto.map((e) => e.toJson()).toList(),
    if (lampiran.isNotEmpty)
      'lampiran': lampiran.map((e) => e.toJson()).toList(),
  };

  factory Catatan.fromJson(Map<String, dynamic> j) => Catatan(
    id: j['id'] as String?,
    judul: (j['judul'] ?? '') as String,
    isi: (j['isi'] ?? '') as String,
    createdAt: (j['createdAt'] as num?)?.toInt(),
    ubahAt: (j['ubahAt'] as num?)?.toInt(),
    semat: j['semat'] == true,
    rekaman: ((j['rekaman'] ?? []) as List)
        .map((e) => Rekaman.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    foto: ((j['foto'] ?? []) as List)
        .map((e) => Foto.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    lampiran: ((j['lampiran'] ?? []) as List)
        .map((e) => Lampiran.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );
}

/// Tanggal jadi YYYY-MM-DD.
///
/// Ditulis sekali di sini dan dipakai semua orang. Sebelumnya tiap layar
/// merangkainya sendiri dengan padLeft, dan satu yang lupa memberi nol di depan
/// menghasilkan kunci yang tak pernah cocok dengan kunci milik layar lain —
/// kegagalan yang tampil sebagai "datanya hilang", bukan sebagai galat.
String tglKunci(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class Settings {
  /// Detik antar pergantian kartu bacaan. 0 = berhenti berputar.
  ///
  /// Sejak 5 Nov 2026 ia tidak punya kendali sendiri lagi: putaran diatur per
  /// koleksi di setelan "Tampilan di Workspace" (perintah Hadi, "putaran
  /// dilebur kedalam koleksi"). Yang tersisa dari angka ini cuma satu
  /// pekerjaan: selang bawaan untuk kartu daftar yang BARU pertama kali
  /// mendapat catatan tampilan ([TampilanKoleksi.bawaan]). Tetap dibaca dan
  /// ditulis apa adanya supaya berkas dan cadangan lama tidak berubah arti.
  int rotasiDetik;

  /// Lama layar pembuka, milidetik. 0 = layar pembuka dilewati.
  ///
  /// Jeda ini tidak menunggu apa pun; seluruh data aplikasi dibaca dalam
  /// puluhan milidetik. Ia sengaja diadakan supaya tips sempat terbaca. Karena
  /// itu ia BOLEH dimatikan: orang yang sudah hafal tipsnya cuma merasa
  /// dihalangi tiap kali membuka aplikasi.
  int pembukaMs;

  /// Tips ditampilkan di layar pembuka?
  ///
  /// Terpisah dari [pembukaMs] dengan sengaja. Ada yang ingin jedanya tetap
  /// ada sebagai peralihan yang halus, tapi tanpa kalimat yang menuntut
  /// dibaca.
  bool pembukaTips;

  /// Kalimat sendiri di layar pembuka, menggantikan tips bawaan.
  ///
  /// Kosong berarti memakai kumpulan tips aplikasi. Yang diisi sendiri tidak
  /// pernah berganti, dan itu memang gunanya: sebagian orang ingin melihat
  /// satu kalimat yang sama tiap membuka aplikasi.
  String pembukaTeks;

  /// Seluruh personalisasi (gaya visual, latar, album, susunan halaman).
  ///
  /// Disimpan sebagai Map mentah, bukan field satu per satu, supaya menambah
  /// pilihan hias baru tidak menuntut perubahan di model, di penyimpanan, dan
  /// di cadangan sekaligus. Bentuknya dijaga oleh Personal.fromJson/toJson.
  Map<String, dynamic> personal;

  /// Kunci aplikasi — SIDIK dari PIN, bukan PIN-nya.
  ///
  /// Yang tersimpan adalah hasil pengadukan berulang dari garam + PIN, jadi
  /// angkanya sendiri tak pernah ada di berkas. Perlu dijelaskan apa yang
  /// SEBENARNYA dilindungi: bukan datanya — catatan harian di sebelahnya tetap
  /// teks biasa, dan siapa pun yang bisa membaca penyimpanan aplikasi bisa
  /// membacanya. Yang dilindungi adalah ANGKANYA, karena orang memakai PIN yang
  /// sama di tempat lain yang jauh lebih berharga.
  ///
  /// Kosong berarti kunci mati.
  String pinSidik;
  String pinGaram;

  /// Boleh membuka dengan sidik jari. PIN tetap ada sebagai jalan masuk
  /// cadangan — sensor yang rusak tak boleh mengunci orang dari catatannya
  /// sendiri.
  bool sidikJari;

  /// Jeda sebelum mengunci lagi sesudah aplikasi ditinggalkan, dalam detik.
  ///
  /// Ada jedanya karena tanpa itu, membuka galeri sebentar untuk memilih satu
  /// gambar latar sudah cukup untuk memaksa PIN diketik ulang — hukuman bagi
  /// pemakaian normal, bukan bagi penyusup. Nol berarti mengunci seketika.
  int kunciSetelahDetik;

  /// Lokasi untuk perhitungan jadwal sholat (lihat `lib/sholat.dart`).
  ///
  /// Disimpan sebagai Map mentah dengan alasan yang sama seperti [personal]:
  /// bentuknya dijaga oleh Lokasi.fromJson/toJson, jadi menambah field baru di
  /// sana tak menuntut perubahan di model, penyimpanan, dan cadangan sekaligus.
  ///
  /// SATU lokasi untuk seluruh aplikasi, bukan per-block. Orang berada di satu
  /// tempat pada satu waktu; dua Sholat Block dengan kota berbeda cuma akan
  /// jadi sumber kebingungan tentang mana yang benar.
  Map<String, dynamic> sholatLokasi;

  /// Waktu sholat mana yang dibunyikan. Kunci = 'subuh'|'dzuhur'|'ashar'|
  /// 'maghrib'|'isya'. Tak ada Imsak & Syuruq: keduanya penanda, bukan waktu
  /// sholat, dan membunyikannya membuat orang mengira ada yang harus dikerjakan.
  Map<String, dynamic> sholatAlarm;

  /// Berapa menit SEBELUM azan alarmnya berbunyi. 0 = tepat waktu.
  ///
  /// Ada karena "diingatkan" dan "sudah lewat" itu dua hal berbeda: alarm yang
  /// berbunyi tepat saat azan sering datang ketika orang masih di jalan.
  int sholatIngatMenit;

  /// URI nada pilihan (dari pemilih nada Android atau berkas sendiri).
  /// Kosong = pakai nada notifikasi bawaan sistem.
  String sholatNada;

  /// Nama nada, untuk ditampilkan. URI mentah tak bisa dibaca manusia.
  String sholatNadaNama;

  bool get adaAlarmSholat => sholatAlarm.values.any((v) => v == true);

  /// Task terbuka yang menunggu sekian hari atau lebih diberi tanda
  /// menganggur (lihat `menganggur` di todo.dart). Workspace v2.
  ///
  /// Ditulis ke berkas HANYA kalau bukan bawaan: berkas lama yang dimuat
  /// lalu disimpan tetap identik. Dibaca lunak: bukan angka atau di luar
  /// 1..60 = bawaan.
  int ambangMenganggur;

  static const ambangMenganggurBawaan = 7;

  /// Sakelar semua pengingat task dan block (B6). Hidup secara bawaan:
  /// pengingat baru baru ada kalau pemakai memasangnya sendiri di menu task
  /// atau menu block. Mati = tak satu pun berbunyi, tetapi setelan tiap
  /// pengingat tetap tersimpan. Ditulis ke berkas HANYA bila false.
  bool ingatTugas;

  Settings({
    this.rotasiDetik = 8,
    this.pembukaMs = 3600,
    this.pembukaTips = true,
    this.pembukaTeks = '',
    this.pinSidik = '',
    this.pinGaram = '',
    this.sidikJari = false,
    this.kunciSetelahDetik = 30,
    this.sholatIngatMenit = 0,
    this.sholatNada = '',
    this.sholatNadaNama = '',
    this.ambangMenganggur = ambangMenganggurBawaan,
    this.ingatTugas = true,
    Map<String, dynamic>? personal,
    Map<String, dynamic>? sholatLokasi,
    Map<String, dynamic>? sholatAlarm,
  }) : personal = personal ?? {},
       sholatLokasi = sholatLokasi ?? {},
       sholatAlarm = sholatAlarm ?? {};

  /// Kunci aktif? Satu-satunya penentunya adalah adanya sidik PIN — sidik jari
  /// tak pernah berdiri sendiri, jadi ia tak ikut menentukan.
  bool get adaKunci => pinSidik.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'rotasiDetik': rotasiDetik,
    'pembukaMs': pembukaMs,
    'pembukaTips': pembukaTips,
    'pembukaTeks': pembukaTeks,
    'pinSidik': pinSidik,
    'pinGaram': pinGaram,
    'sidikJari': sidikJari,
    'kunciSetelahDetik': kunciSetelahDetik,
    'personal': personal,
    'sholatLokasi': sholatLokasi,
    'sholatAlarm': sholatAlarm,
    'sholatIngatMenit': sholatIngatMenit,
    'sholatNada': sholatNada,
    'sholatNadaNama': sholatNadaNama,
    // Ditulis HANYA kalau bukan bawaan, beda dari kunci Settings lain.
    if (ambangMenganggur != ambangMenganggurBawaan)
      'ambangMenganggur': ambangMenganggur,
    if (!ingatTugas) 'ingatTugas': false,
  };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
    rotasiDetik: (j['rotasiDetik'] as num?)?.toInt() ?? 8,
    // Berkas state dari versi sebelum 5.0.2 tak punya ketiganya. Bawaan
    // di sini HARUS sama dengan perilaku lama, kalau tidak pembaruan
    // aplikasi diam-diam mengubah sesuatu yang tak pernah disentuh
    // pemiliknya.
    pembukaMs: (j['pembukaMs'] as num?)?.toInt() ?? 3600,
    pembukaTips: j['pembukaTips'] as bool? ?? true,
    pembukaTeks: (j['pembukaTeks'] ?? '') as String,
    pinSidik: (j['pinSidik'] ?? '') as String,
    pinGaram: (j['pinGaram'] ?? '') as String,
    sidikJari: j['sidikJari'] == true,
    kunciSetelahDetik: (j['kunciSetelahDetik'] as num?)?.toInt() ?? 30,
    personal: j['personal'] == null
        ? {}
        : Map<String, dynamic>.from(j['personal'] as Map),
    sholatLokasi: j['sholatLokasi'] == null
        ? {}
        : Map<String, dynamic>.from(j['sholatLokasi'] as Map),
    sholatAlarm: j['sholatAlarm'] == null
        ? {}
        : Map<String, dynamic>.from(j['sholatAlarm'] as Map),
    sholatIngatMenit: (j['sholatIngatMenit'] as num?)?.toInt() ?? 0,
    sholatNada: (j['sholatNada'] ?? '') as String,
    sholatNadaNama: (j['sholatNadaNama'] ?? '') as String,
    ambangMenganggur: _ambangAtau(j['ambangMenganggur']),
    ingatTugas: j['ingatTugas'] != false,
  );
}

/// [Settings.ambangMenganggur] dibaca LUNAK: bilangan bulat 1..60, selain
/// itu bawaan.
int _ambangAtau(Object? v) {
  final n = v is num && v == v.roundToDouble() ? v.toInt() : null;
  return n != null && n >= 1 && n <= 60 ? n : Settings.ambangMenganggurBawaan;
}

/// Seluruh keadaan aplikasi yang bertahan antar sesi.
class AppState {
  /// Tanggal hari ini (YYYY-MM-DD, tanggal HP). Disegarkan saat aplikasi
  /// dibuka dan saat kembali ke depan; tidak maju lewat tombol apa pun.
  String tanggal;

  List<Block> blocks;

  List<Catatan> catatan;

  Settings settings;

  /// Skema data Workspace. 2 = To Do Block per folder (Workspace v2).
  /// Berkas tanpa kunci ini dibaca 1, dan `Store.load` memigrasikannya
  /// sebelum apa pun memakainya. State baru selalu 2.
  int skemaWorkspace;

  /// Isi tiap To Do Block per id block, dari `Data/Todo/<folder>/`.
  ///
  /// TIDAK masuk [toJson]: diisi `Store.muatTodo` dan ditulis `Store.save`
  /// ke folder block-nya masing-masing.
  final Map<String, IsiTodo> todo = {};

  AppState({
    required this.tanggal,
    List<Block>? blocks,
    List<Catatan>? catatan,
    Settings? settings,
    this.skemaWorkspace = 2,
  }) : blocks = blocks ?? [],
       catatan = catatan ?? [],
       settings = settings ?? Settings();

  List<Block> get blockAktif {
    final b = blocks.where((e) => e.aktif).toList()
      ..sort((a, c) => a.order.compareTo(c.order));
    return b;
  }

  /// To Do Block aktif, urut order lalu id. Satu-satunya isi Workspace.
  List<Block> get todoAktif =>
      blocks.where((b) => b.aktif && b.type == BlockType.todo).toList()
        ..sort((a, b) {
          final o = a.order.compareTo(b.order);
          return o != 0 ? o : a.id.compareTo(b.id);
        });

  /// Isi To Do Block [blockId]. Dibuat kosong kalau belum ada.
  IsiTodo isiTodo(String blockId) =>
      todo.putIfAbsent(blockId, () => IsiTodo.kosong(blockId));

  /// Urutan untuk To Do Block baru: satu di atas urutan terbesar To Do
  /// Block aktif, jadi block baru selalu tampil PALING BAWAH.
  ///
  /// Bukan `todoAktif.length`: urutan block bisa berlubang (block yang
  /// diarsipkan, data dari pembaruan Workspace yang mempertahankan urutan
  /// lama), dan panjang daftar lalu jatuh di tengah atau kembar dengan
  /// urutan yang sudah dipakai.
  int get urutanBlockBaru =>
      todoAktif.fold<int>(-1, (m, b) => b.order > m ? b.order : m) + 1;

  /// Ganti SELURUH isi state ini dengan isi [lain], di tempat.
  ///
  /// Di tempat, bukan objek baru: semua halaman memegang objek AppState
  /// yang sama. Dipakai sesudah cadangan dipulihkan, supaya tak satu pun
  /// bagian state lama (Catatan, Settings, task) tertinggal
  /// di memori lalu ikut tersimpan menimpa hasil pemulihan.
  void gantiIsi(AppState lain) {
    tanggal = lain.tanggal;
    blocks = lain.blocks;
    catatan = lain.catatan;
    settings = lain.settings;
    skemaWorkspace = lain.skemaWorkspace;
    todo
      ..clear()
      ..addAll(lain.todo);
  }

  Map<String, dynamic> toJson() => {
    'tanggal': tanggal,
    'skemaWorkspace': skemaWorkspace,
    'settings': settings.toJson(),
    'blocks': blocks.map((e) => e.toJson()).toList(),
    'catatan': catatan.map((e) => e.toJson()).toList(),
  };

  factory AppState.fromJson(Map<String, dynamic> j) => AppState(
    tanggal: (j['tanggal'] ?? '') as String,
    skemaWorkspace: skemaDari(j['skemaWorkspace']),
    settings: Settings.fromJson(Map<String, dynamic>.from(j['settings'] ?? {})),
    // Block Financial dibuang di sini (keputusan pemilik 4 Nov 2026: fitur
    // uang dihapus tanpa arsip). Jenis block lain dibiarkan seperti adanya.
    blocks: ((j['blocks'] ?? []) as List)
        .map((e) => Block.fromJson(Map<String, dynamic>.from(e)))
        .where((b) => b.type != BlockType.financial)
        .toList(),
    catatan: ((j['catatan'] ?? []) as List)
        .map((e) => Catatan.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );
}

/// Nilai `skemaWorkspace` di berkas. Tidak ada atau tak terbaca = 1 (data
/// sebelum Workspace v2, wajib dimigrasikan).
int skemaDari(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? 1;
  return 1;
}

String tanggalKunci(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
