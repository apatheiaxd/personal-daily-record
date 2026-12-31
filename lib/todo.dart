/// To Do Block (Workspace v2): task milik tepat satu block.
///
/// ## Bentuk data
///
/// Satu To Do Block = satu folder `Data/Todo/<folder>/` berisi:
///
/// ```
/// belum.json    task yang belum dikerjakan ([IsiTodo.belumJson]).
/// selesai.json  riwayat block: setiap penyelesaian dan setiap task yang
///               dihapus ([IsiTodo.selesaiJson]).
/// README.txt    nama block dan penjelasan dua berkas di atas
///               ([readmeTodo]), supaya folder ber-ID tetap terbaca dari
///               file manager.
/// ```
///
/// Daftar block sendiri (id, nama, urutan) tetap di `state.json`. Isi
/// folder dimuat ke [AppState.todo] oleh `Store.muatTodo` dan ditulis
/// `Store.save`, HANYA untuk block yang [IsiTodo.kotor].
///
/// ## Satu jenis task
///
/// Dicentang langsung pindah ke `selesai.json` dan hilang dari block
/// ([centang]). Bisa dikembalikan dari Riwayat ([kembalikan]). Task juga bisa
/// dipindah ke block lain (dua fase tulis, lihat [PindahTanda] dan
/// `Store.pindahTask`), disemat, dan diurutkan manual di tampilan Daftar
/// ([bandingDaftar]).
///
/// Loop dan Next Day dihapus pada 4 Nov 2026. Berkas lama yang memuat task
/// Loop tetap terbaca: task-nya jadi task biasa yang terbuka, dan riwayat
/// penyelesaiannya tetap di `selesai.json`.
///
/// Task tidak punya jam atau tenggat. Task yang tidak dicentang tidak pernah
/// dianggap gagal atau selesai oleh apa pun di sini.
library;

import 'dart:convert';
import 'dart:math';

import 'impor_data.dart' show TaskImpor;
import 'models.dart';

/// Jenis task: tinggal satu sejak Loop dihapus. Di berkas ditulis `once`.
enum JenisTask { once }

/// [JenisTask] dari teks berkas, atau null kalau bukan `once`/`loop`. Berkas
/// lama yang menulis `loop` dibaca sebagai `once`.
JenisTask? jenisTaskDari(Object? v) => switch (v) {
  'once' || 'loop' => JenisTask.once,
  _ => null,
};

final _polaTanggal = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Teks berbentuk tanggal YYYY-MM-DD yang benar-benar terbaca.
bool tanggalSah(Object? v) =>
    v is String && _polaTanggal.hasMatch(v) && DateTime.tryParse(v) != null;

/// Hari PDR (YYYY-MM-DD) dari milidetik epoch, menurut jam lokal HP.
String tanggalDariMs(int ms) =>
    tanggalKunci(DateTime.fromMillisecondsSinceEpoch(ms));

const _singkatanHari = {
  'sen': 'senin',
  'sel': 'selasa',
  'rab': 'rabu',
  'kam': 'kamis',
  'jum': 'jumat',
  "jum'at": 'jumat',
  'sab': 'sabtu',
  'min': 'minggu',
};

/// Kunci hari ([hariUrut]) dari nama hari yang diketik orang, atau null.
///
/// Menerima nama lengkap (`senin`) dan singkatan tiga huruf (`sen`), tanpa
/// beda huruf besar kecil. Dipakai berkas `belum.json` dan Impor.
String? kunciHariDari(Object? v) {
  if (v is! String) return null;
  final s = v.trim().toLowerCase();
  if (hariUrut.contains(s)) return s;
  return _singkatanHari[s];
}

// ─────────────────────────── Frekuensi ───────────────────────────

/// Hari-hari pengingat berbunyi: Setiap hari, atau Hari tertentu dalam
/// seminggu.
///
/// Satu hari terpilih = mingguan. Ketujuh hari terpilih disimpan sebagai
/// Setiap hari, supaya satu arti tidak punya dua bentuk di berkas.
class Frekuensi {
  /// Kunci hari terpilih, urut Senin sampai Minggu. null = Setiap hari.
  final List<String>? hari;

  const Frekuensi.setiapHari() : hari = null;
  const Frekuensi._(this.hari);

  /// Hari tertentu. Nama disaring ke [hariUrut] (singkatan diterima), yang
  /// kembar dibuang, lalu diurutkan. Tujuh hari = [Frekuensi.setiapHari].
  /// Tanpa satu hari pun yang sah: [ArgumentError].
  factory Frekuensi.hariTertentu(Iterable<String> h) {
    final dipilih = <String>{};
    for (final x in h) {
      final k = kunciHariDari(x);
      if (k != null) dipilih.add(k);
    }
    if (dipilih.isEmpty) {
      throw ArgumentError.value(h, 'h', 'pilih minimal satu hari');
    }
    if (dipilih.length == hariUrut.length) {
      return const Frekuensi.setiapHari();
    }
    return Frekuensi._(
      List.unmodifiable([
        for (final k in hariUrut)
          if (dipilih.contains(k)) k,
      ]),
    );
  }

  bool get setiapHari => hari == null;

  /// Bentuk berkas: `"harian"` atau daftar kunci hari.
  Object toJson() => hari == null ? 'harian' : List<String>.of(hari!);

  /// Dibaca LUNAK: `harian`/`setiap hari`/`daily` = Setiap hari; satu nama
  /// hari, daftar nama hari, atau teks berisi nama hari yang dipisah koma
  /// atau spasi = Hari tertentu. Selain itu, atau kosong = Setiap hari.
  static Frekuensi dariJson(Object? v) {
    if (v is String) {
      final s = v.trim().toLowerCase();
      if (const ['harian', 'setiap hari', 'tiap hari', 'daily'].contains(s)) {
        return const Frekuensi.setiapHari();
      }
      return _dariDaftar(s.split(RegExp(r'[\s,;/]+')));
    }
    if (v is List) return _dariDaftar(v);
    return const Frekuensi.setiapHari();
  }

  static Frekuensi _dariDaftar(Iterable<Object?> v) {
    final k = [for (final x in v) ?kunciHariDari(x)];
    return k.isEmpty ? const Frekuensi.setiapHari() : Frekuensi.hariTertentu(k);
  }

  /// "Setiap hari", "Setiap Senin", atau "Senin, Kamis".
  String get label {
    final h = hari;
    if (h == null) return 'Setiap hari';
    if (h.length == 1) return 'Setiap ${hariLabel[h.single]}';
    return h.map((e) => hariLabel[e]).join(', ');
  }

  @override
  bool operator ==(Object other) =>
      other is Frekuensi &&
      (hari == null
          ? other.hari == null
          : other.hari != null && hari!.join(',') == other.hari!.join(','));

  @override
  int get hashCode => hari == null ? 0 : hari!.join(',').hashCode;

  @override
  String toString() => 'Frekuensi($label)';
}

// ─────────────────────────── task dan entri ───────────────────────────

/// Tanda "baru dipindah dari block [dari]", dicatat di salinan task yang
/// ditulis ke block tujuan SEBELUM task-nya dibuang dari block asal.
///
/// Tanda ini hanya berguna kalau aplikasi mati di antara dua penulisan itu:
/// saat dimuat, task yang sama ada di dua block, dan [rapikanSemua] memakai
/// tanda ini untuk tahu mana yang baru dan mana yang tertinggal. Tanda yang
/// tak dibutuhkan lagi (id task sudah unik) dibuang saat muat berikutnya.
class PindahTanda {
  /// ID block asal.
  final String dari;

  /// Milidetik jam HP saat dipindah.
  final int at;

  const PindahTanda({required this.dari, required this.at});

  Map<String, dynamic> toJson() => {'dari': dari, 'at': at};

  /// null kalau `dari` bukan teks tak kosong atau `at` bukan angka. Dibaca
  /// lunak: tanda yang rusak sama dengan tak ada tanda.
  static PindahTanda? dariJson(Object? j) {
    if (j is! Map) return null;
    final dari = j['dari'], at = j['at'];
    if (dari is! String || dari.isEmpty || at is! num) return null;
    return PindahTanda(dari: dari, at: at.toInt());
  }
}

/// Pengingat jam-harian untuk satu task atau satu To Do Block (B6).
///
/// Berbunyi pada [menit] (0..1439, menit sejak 00.00 jam HP) di hari-hari
/// [frekuensi], dan HANYA kalau saat itu masih ada yang terbuka. Pengingat
/// tidak pernah mencentang dan tidak mengubah apa pun. Tak punya jenis
/// sendiri: [Frekuensi] dipakai ulang supaya "Setiap hari" dan "Hari
/// tertentu" berarti hal yang sama di mana-mana.
///
/// Bentuk berkas: `{"menit": 540, "hari": ["senin","kamis"], "aktif": false}`.
/// `hari` hanya ditulis bila bukan Setiap hari, `aktif` hanya bila false.
/// [aktif] false = setelannya disimpan tetapi tidak berbunyi.
class IngatTodo {
  final int menit;
  final Frekuensi frekuensi;
  final bool aktif;

  const IngatTodo({
    required this.menit,
    this.frekuensi = const Frekuensi.setiapHari(),
    this.aktif = true,
  });

  IngatTodo salin({int? menit, Frekuensi? frekuensi, bool? aktif}) => IngatTodo(
    menit: menit ?? this.menit,
    frekuensi: frekuensi ?? this.frekuensi,
    aktif: aktif ?? this.aktif,
  );

  Map<String, dynamic> toJson() => {
    'menit': menit,
    if (!frekuensi.setiapHari) 'hari': List<String>.of(frekuensi.hari!),
    if (!aktif) 'aktif': false,
  };

  /// null kalau `menit` bukan bilangan bulat 0..1439. Selebihnya LUNAK:
  /// `hari` yang tak terbaca atau lengkap tujuh hari berarti Setiap hari, dan
  /// `aktif` hanya false kalau memang `false`.
  static IngatTodo? dariJson(Object? j) {
    if (j is! Map) return null;
    final m = j['menit'];
    if (m is! num ||
        !m.isFinite ||
        m != m.truncateToDouble() ||
        m < 0 ||
        m >= 24 * 60) {
      return null;
    }
    return IngatTodo(
      menit: m.toInt(),
      frekuensi: Frekuensi.dariJson(j['hari']),
      aktif: j['aktif'] != false,
    );
  }

  /// "Pengingat 09.00" atau "Pengingat 09.00 · Sen, Kam". Penanda kecil di
  /// bawah teks task dan nama block.
  String get label {
    final h = frekuensi.hari;
    final hari = h == null
        ? ''
        : ' · ${h.map((e) => hariPendek[e]).join(', ')}';
    return 'Pengingat ${teksJam(menit)}$hari';
  }

  @override
  bool operator ==(Object other) =>
      other is IngatTodo &&
      other.menit == menit &&
      other.frekuensi == frekuensi &&
      other.aktif == aktif;

  @override
  int get hashCode => Object.hash(menit, frekuensi, aktif);

  @override
  String toString() => 'IngatTodo($label${aktif ? '' : ', mati'})';
}

/// Satu task di `belum.json`.
class TodoTask {
  final String id;
  String teks;
  final JenisTask jenis;
  final int createdAt;

  /// Tampil di block dan bisa dicentang. Selalu true sejak Loop dihapus: task
  /// yang sudah dicentang keluar dari `belum.json`. Kunci ini tetap ditulis
  /// supaya bentuk berkas lama tidak berubah.
  bool terbuka;

  /// Milidetik penyelesaian terakhir, atau null kalau belum pernah.
  int? terakhirSelesai;

  /// Berapa kali diselesaikan. Hanya terisi pada task yang dulunya Loop;
  /// task yang dibuat sebagai task biasa selalu 0.
  int jumlahSelesai;

  /// Urutan manual di tampilan Daftar ([bandingDaftar]), atau null kalau
  /// task ini belum pernah diurutkan.
  int? urut;

  /// Milidetik task ini disemat, atau null kalau tidak tersemat. Yang
  /// tersemat selalu tampil di atas daftar block.
  int? sematAt;

  /// Pengingat jam-harian khusus task ini ([IngatTodo]), atau null. Ikut
  /// task ke mana pun ia pergi (pindah block, kembalikan dari Riwayat).
  /// Berbunyi hanya selama task ini masih terbuka.
  IngatTodo? ingat;

  /// Tanda pindah block ([PindahTanda]), atau null. Sementara saja.
  PindahTanda? pindah;

  TodoTask({
    required this.id,
    required this.teks,
    required this.jenis,
    required this.createdAt,
    this.terbuka = true,
    this.terakhirSelesai,
    this.jumlahSelesai = 0,
    this.urut,
    this.sematAt,
    this.ingat,
    this.pindah,
  });

  bool get tersemat => sematAt != null;

  /// Salinan lepas dengan SEMUA isian yang sama, kecuali [id] yang diganti.
  /// Satu-satunya jalan membangun ulang task di berkas ini: tiap kunci baru
  /// cukup ditambahkan di sini, tidak di tiga tempat.
  TodoTask _salin({String? id}) => TodoTask(
    id: id ?? this.id,
    teks: teks,
    jenis: jenis,
    createdAt: createdAt,
    terbuka: terbuka,
    terakhirSelesai: terakhirSelesai,
    jumlahSelesai: jumlahSelesai,
    urut: urut,
    sematAt: sematAt,
    ingat: ingat,
    pindah: pindah,
  );

  /// Urutan kunci tetap: id, teks, jenis, createdAt, terbuka,
  /// terakhirSelesai?, jumlahSelesai, urut?, sematAt?, ingat?, pindah?. Kunci
  /// yang kosong tidak ditulis. Kunci Loop lama (`frekuensi`, `siklus`) tidak
  /// dikenal lagi dan hilang saat berkasnya ditulis ulang.
  Map<String, dynamic> toJson() => {
    'id': id,
    'teks': teks,
    'jenis': jenis.name,
    'createdAt': createdAt,
    'terbuka': terbuka,
    if (terakhirSelesai != null) 'terakhirSelesai': terakhirSelesai,
    'jumlahSelesai': jumlahSelesai,
    if (urut != null) 'urut': urut,
    if (sematAt != null) 'sematAt': sematAt,
    if (ingat != null) 'ingat': ingat!.toJson(),
    if (pindah != null) 'pindah': pindah!.toJson(),
  };

  /// null kalau kunci wajib (`id`, `teks`, `jenis`, `createdAt`) rusak.
  /// Kunci lain dibaca lunak. Task selalu dibaca terbuka: task yang tertutup
  /// tak tampil di mana pun dan tak bisa dicentang, jadi menyembunyikannya
  /// sama dengan menghilangkannya. Itu juga cara Loop lama yang tertutup
  /// dibaca: task-nya terbuka lagi sebagai task biasa.
  static TodoTask? dariJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], teks = j['teks'], dibuat = j['createdAt'];
    final jenis = jenisTaskDari(j['jenis']);
    if (id is! String || id.isEmpty || teks is! String || jenis == null) {
      return null;
    }
    if (dibuat is! num) return null;
    final jumlah = j['jumlahSelesai'];
    final terakhir = j['terakhirSelesai'];
    final urut = j['urut'];
    final semat = j['sematAt'];
    return TodoTask(
      id: id,
      teks: teks,
      jenis: jenis,
      createdAt: dibuat.toInt(),
      terakhirSelesai: terakhir is num ? terakhir.toInt() : null,
      jumlahSelesai: jumlah is num && jumlah >= 0 ? jumlah.toInt() : 0,
      // Kunci baru dibaca lunak: yang salah tipe dianggap tak ada, dan satu
      // kunci tambahan tak boleh membuat seluruh block dianggap rusak.
      urut: urut is num && urut >= 0 ? urut.toInt() : null,
      sematAt: semat is num ? semat.toInt() : null,
      ingat: IngatTodo.dariJson(j['ingat']),
      pindah: PindahTanda.dariJson(j['pindah']),
    );
  }
}

/// Status entri `selesai.json`.
const statusSelesai = 'selesai';
const statusDihapus = 'dihapus';

/// Satu entri di `selesai.json`: satu penyelesaian, atau satu task dihapus.
///
/// Mencatat teks SAAT kejadian. Mengubah teks task sesudahnya tidak
/// mengubah entri lama.
class EntriTodo {
  final String id;

  /// [statusSelesai] atau [statusDihapus]. Yang dihapus tidak pernah
  /// dihitung sebagai penyelesaian.
  final String status;
  final String taskId;
  final String teks;
  final JenisTask jenis;

  /// Milidetik jam HP saat kejadian.
  final int at;

  /// Hari saat kejadian (YYYY-MM-DD, tanggal HP).
  final String hari;

  /// Salinan task saat kejadian (Once selesai dan semua yang dihapus),
  /// bahan [kembalikan].
  final Map<String, dynamic>? task;

  /// `impor`, `widget`, `migrasi`, atau null (dari layar aplikasi).
  final String? sumber;

  const EntriTodo({
    required this.id,
    required this.status,
    required this.taskId,
    required this.teks,
    required this.jenis,
    required this.at,
    required this.hari,
    this.task,
    this.sumber,
  });

  bool get selesai => status == statusSelesai;
  bool get dihapus => status == statusDihapus;

  /// Urutan kunci tetap: id, status, taskId, teks, jenis, at, hari, task?,
  /// sumber?. Kunci `siklus` milik Loop lama tidak dikenal lagi.
  Map<String, dynamic> toJson() => {
    'id': id,
    'status': status,
    'taskId': taskId,
    'teks': teks,
    'jenis': jenis.name,
    'at': at,
    'hari': hari,
    if (task != null) 'task': task,
    if (sumber != null) 'sumber': sumber,
  };

  /// null kalau kunci wajib rusak. `task` dan `sumber` lunak.
  static EntriTodo? dariJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], status = j['status'], taskId = j['taskId'];
    final teks = j['teks'], at = j['at'], hari = j['hari'];
    final jenis = jenisTaskDari(j['jenis']);
    if (id is! String || id.isEmpty) return null;
    if (status != statusSelesai && status != statusDihapus) return null;
    if (taskId is! String || taskId.isEmpty || teks is! String) return null;
    if (jenis == null || at is! num || !tanggalSah(hari)) return null;
    final task = j['task'], sumber = j['sumber'];
    return EntriTodo(
      id: id,
      status: status as String,
      taskId: taskId,
      teks: teks,
      jenis: jenis,
      at: at.toInt(),
      hari: hari as String,
      task: task is Map ? Map<String, dynamic>.from(task) : null,
      sumber: sumber is String && sumber.isNotEmpty ? sumber : null,
    );
  }

  /// Salinan dengan id atau taskId lain. Dipakai [rapikanSemua].
  EntriTodo _ganti({String? id, String? taskId, Map<String, dynamic>? task}) =>
      EntriTodo(
        id: id ?? this.id,
        status: status,
        taskId: taskId ?? this.taskId,
        teks: teks,
        jenis: jenis,
        at: at,
        hari: hari,
        task: task ?? this.task,
        sumber: sumber,
      );
}

/// Isi satu To Do Block di memori: isi `belum.json` dan `selesai.json`.
class IsiTodo {
  final String blockId;
  final List<TodoTask> task;
  final List<EntriTodo> entri;

  /// Berkas ada tapi tak terbaca. Block rusak TIDAK PERNAH ditulis, oleh
  /// apa pun, supaya tak ada baris yang hilang diam-diam. Isinya kosong di
  /// memori.
  bool rusak = false;
  String? galat;

  /// Perlu ditulis ke disk pada penyimpanan berikutnya. Tidak disimpan.
  bool kotor = false;

  /// Galat penyimpanan terakhir yang gagal menulis folder block ini, atau
  /// null kalau penulisan terakhirnya berhasil. Tidak disimpan. Selama
  /// terisi, block tetap [kotor] dan kartunya memberi tahu bahwa perubahan
  /// terakhirnya belum sampai ke folder.
  String? galatTulis;

  /// Urutan tulis: true = `belum.json` dulu. Berkas yang MENAMBAH informasi
  /// selalu ditulis lebih dulu, jadi mati di antara dua rename paling buruk
  /// menyisakan duplikat (dirapikan [rapikanSemua]), bukan task yang hilang.
  bool belumDulu = false;

  /// Isi block ini yang didapat lagi dengan membaca foldernya, sebagai teks
  /// `belum.json` dan `selesai.json`: hasil muat terakhir, atau isi yang
  /// terakhir BERHASIL ditulis. Tidak disimpan. Null kalau block ini belum
  /// pernah dimuat atau ditulis (block baru, salinan).
  ///
  /// [kotor] saja tidak menjawab apakah memori menyimpan perubahan yang tak
  /// ada di folder. Muat juga menandai kotor kalau berkasnya tidak ada atau
  /// [rapikanSemua] memperbaiki sesuatu, padahal block seperti itu tak
  /// menyimpan apa pun selain hasil membaca foldernya ([adaPerubahan]
  /// false). Muat ulang (`Store.muatUlang`) harus membacanya lagi, misalnya
  /// sesudah foldernya dikembalikan dari luar aplikasi; mempertahankannya
  /// membuat penyimpanan berikutnya menimpa berkas yang dikembalikan itu.
  (String, String)? isiFolder;

  IsiTodo.kosong(this.blockId) : task = [], entri = [];

  /// Isi di memori sebagai teks `belum.json` dan `selesai.json`, persis
  /// seperti yang ditulis `Store.save`.
  (String, String) teksBerkas() =>
      (teksBerkasTodo(belumJson()), teksBerkasTodo(selesaiJson()));

  /// Memori menyimpan sesuatu yang tidak didapat lagi dengan membaca folder
  /// block ini: ada perubahan sesudah muat atau sesudah penulisan terakhir
  /// yang berhasil ([isiFolder]). Dibandingkan dari isinya, bukan dari tanda
  /// [kotor], jadi perubahan yang dibatalkan sampai isinya kembali persis
  /// seperti di folder juga dianggap tak ada.
  bool get adaPerubahan => isiFolder == null || teksBerkas() != isiFolder;

  TodoTask? cari(String taskId) {
    for (final t in task) {
      if (t.id == taskId) return t;
    }
    return null;
  }

  EntriTodo? cariEntri(String entriId) {
    for (final e in entri) {
      if (e.id == entriId) return e;
    }
    return null;
  }

  /// Task yang tampil dan bisa dicentang.
  Iterable<TodoTask> get terbuka => task.where((t) => t.terbuka);

  /// Penyelesaian (bukan yang dihapus) pada hari PDR [hari].
  int selesaiPada(String hari) =>
      entri.where((e) => e.selesai && e.hari == hari).length;

  Map<String, dynamic> belumJson() => {
    'format': 'pdr-todo-belum',
    'versi': 1,
    'blockId': blockId,
    'task': [for (final t in task) t.toJson()],
  };

  Map<String, dynamic> selesaiJson() => {
    'format': 'pdr-todo-selesai',
    'versi': 1,
    'blockId': blockId,
    'entri': [for (final e in entri) e.toJson()],
  };

  /// Daftar task dari isi `belum.json`. Melempar [FormatException] kalau
  /// berkasnya tak sah, akarnya bukan objek, `task` bukan daftar, atau ADA
  /// SATU butir yang kunci wajibnya rusak.
  static List<TodoTask> taskDariBerkas(String teks) {
    final daftar = _daftarDari(teks, 'task', 'belum.json');
    final out = <TodoTask>[];
    for (var i = 0; i < daftar.length; i++) {
      final t = TodoTask.dariJson(daftar[i]);
      if (t == null) {
        throw FormatException('belum.json: task ke-${i + 1} tidak terbaca.');
      }
      out.add(t);
    }
    return out;
  }

  /// Daftar entri dari isi `selesai.json`, aturannya sama dengan
  /// [taskDariBerkas].
  static List<EntriTodo> entriDariBerkas(String teks) {
    final daftar = _daftarDari(teks, 'entri', 'selesai.json');
    final out = <EntriTodo>[];
    for (var i = 0; i < daftar.length; i++) {
      final e = EntriTodo.dariJson(daftar[i]);
      if (e == null) {
        throw FormatException('selesai.json: entri ke-${i + 1} tidak terbaca.');
      }
      out.add(e);
    }
    return out;
  }

  static List<Object?> _daftarDari(String teks, String kunci, String nama) {
    final Object? akar;
    try {
      akar = jsonDecode(teks);
    } on FormatException {
      throw FormatException('$nama bukan JSON yang sah.');
    }
    if (akar is! Map) throw FormatException('$nama tidak berisi objek JSON.');
    final daftar = akar[kunci];
    if (daftar is! List) {
      throw FormatException('$nama tidak punya daftar "$kunci".');
    }
    return daftar;
  }
}

/// Teks berkas Todo: JSON berindentasi dua spasi, supaya terbaca manusia.
String teksBerkasTodo(Map<String, dynamic> isi) =>
    const JsonEncoder.withIndent('  ').convert(isi);

/// Nama folder block di `Data/Todo/`: ID-nya sendiri kalau aman sebagai nama
/// folder, selain itu `id-` + heksadesimal UTF-8 ID-nya (tetap, tanpa
/// tabrakan). ID buatan aplikasi selalu bentuk pertama.
String idFolder(String blockId) {
  if (RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(blockId)) return blockId;
  return 'id-${utf8.encode(blockId).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
}

/// Isi `README.txt` satu To Do Block. Berubah saat nama atau status block
/// berubah, dan saat itulah ia ditulis ulang.
String readmeTodo(Block b) {
  final status = b.archivedAt == null
      ? 'aktif'
      : 'diarsipkan sejak ${tanggalDariMs(b.archivedAt!)}';
  return 'To Do Block: ${b.name}\n'
      'ID: ${b.id}\n'
      'Status: $status\n'
      '\n'
      'Folder ini milik satu To Do Block di Personal Daily Record. Nama folder\n'
      'memakai ID block supaya tidak berubah saat block diganti nama. Nama di\n'
      'atas ikut diperbarui setiap kali block diganti nama.\n'
      '\n'
      'belum.json   : task yang belum dikerjakan.\n'
      'selesai.json : riwayat block ini, yaitu setiap penyelesaian dan setiap\n'
      '               task yang dihapus. Task yang dihapus tidak dihitung\n'
      '               selesai.\n'
      '\n'
      'Kedua berkas ditulis ulang oleh aplikasi setiap ada perubahan. Kalau ingin\n'
      'menyunting tangan, lakukan saat aplikasi tertutup. Kunci yang tidak\n'
      'dikenal aplikasi akan dibuang. Berkas yang tidak terbaca tidak akan\n'
      'ditimpa aplikasi.\n';
}

// ─────────────────────────── operasi ───────────────────────────

final _acak = Random();

/// ID baru, pola yang sama dengan ID lain di aplikasi (milidetik + acak,
/// basis 36), dijamin tak kembar di dalam [isi].
String idBaru([IsiTodo? isi]) {
  while (true) {
    final id =
        '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'
        '${_acak.nextInt(1 << 20).toRadixString(36)}';
    if (isi == null || (isi.cari(id) == null && isi.cariEntri(id) == null)) {
      return id;
    }
  }
}

int _kini() => DateTime.now().millisecondsSinceEpoch;

/// Waktu pembuatan task baru di [isi]: sekarang, tetapi tak pernah sama
/// dengan atau lebih awal dari task yang sudah ada. Banyak task yang
/// ditambahkan dalam satu ketukan jatuh di milidetik yang sama, dan urutan
/// Daftar (createdAt, lalu id) akan mengacaknya; urutan tambah harus jadi
/// urutan tampil.
int _waktuBaru(IsiTodo isi) {
  var t = _kini();
  for (final x in isi.task) {
    if (x.createdAt >= t) t = x.createdAt + 1;
  }
  return t;
}

/// Tambah satu task ke [isi].
///
/// [hariPdr] tidak dipakai lagi sejak Loop dihapus; parameternya dipertahankan
/// supaya pemanggil lama tetap jalan.
TodoTask tambahTask(
  IsiTodo isi, {
  required String teks,
  JenisTask jenis = JenisTask.once,
  String? hariPdr,
  int? kini,
}) {
  final t = TodoTask(
    id: idBaru(isi),
    teks: teks.trim(),
    jenis: jenis,
    createdAt: kini ?? _waktuBaru(isi),
  );
  isi.task.add(t);
  isi.kotor = true;
  return t;
}

/// Centang task [taskId]: entri `selesai` lengkap dengan salinan task-nya,
/// lalu task hilang dari block. null kalau task-nya tak ada.
EntriTodo? centang(
  IsiTodo isi,
  String taskId, {
  required String hariPdr,
  int? at,
  String? sumber,
}) {
  final t = isi.cari(taskId);
  if (t == null) return null;
  final e = EntriTodo(
    id: idBaru(isi),
    status: statusSelesai,
    taskId: t.id,
    teks: t.teks,
    jenis: JenisTask.once,
    at: at ?? _kini(),
    hari: hariPdr,
    task: t.toJson(),
    sumber: sumber,
  );
  isi.entri.add(e);
  isi.task.remove(t);
  isi.belumDulu = false;
  isi.kotor = true;
  return e;
}

/// Bisakah entri [e] dikembalikan jadi task? Penyelesaian atau penghapusan
/// yang membawa salinan task-nya, selama salinannya terbaca dan task dengan id
/// itu tidak sedang ada di block. Penyelesaian Loop lama tidak membawa salinan,
/// jadi tidak bisa dikembalikan.
bool bisaKembalikan(IsiTodo isi, EntriTodo e) {
  if (e.task == null) return false;
  if (TodoTask.dariJson(e.task) == null) return false;
  return isi.cari(e.taskId) == null;
}

/// Kembalikan task dari entri [entriId]: entrinya hilang dari riwayat,
/// task-nya kembali ke block dengan id dan createdAt yang sama. null kalau
/// tak boleh ([bisaKembalikan]).
TodoTask? kembalikan(IsiTodo isi, String entriId) {
  final e = isi.cariEntri(entriId);
  if (e == null || !bisaKembalikan(isi, e)) return null;
  final t = TodoTask.dariJson(e.task)!;
  // Tanda pindah di salinan riwayat hanya berlaku saat itu.
  t.pindah = null;
  isi.task.add(t);
  isi.entri.remove(e);
  isi.belumDulu = true;
  isi.kotor = true;
  return t;
}

/// Hapus task = ARSIPKAN: pindah ke riwayat berstatus dihapus, tidak
/// dihitung selesai, dan bisa dikembalikan.
EntriTodo? hapusTask(
  IsiTodo isi,
  String taskId, {
  required String hariPdr,
  int? at,
}) {
  final t = isi.cari(taskId);
  if (t == null) return null;
  final e = EntriTodo(
    id: idBaru(isi),
    status: statusDihapus,
    taskId: t.id,
    teks: t.teks,
    jenis: t.jenis,
    at: at ?? _kini(),
    hari: hariPdr,
    task: t.toJson(),
  );
  isi.entri.add(e);
  isi.task.remove(t);
  isi.belumDulu = false;
  isi.kotor = true;
  return e;
}

/// Ubah teks task. Teks kosong ditolak. Entri lama tetap mencatat teks saat
/// kejadiannya.
bool ubahTeks(IsiTodo isi, String taskId, String teks) {
  final t = isi.cari(taskId);
  final baru = teks.trim();
  if (t == null || baru.isEmpty) return false;
  if (t.teks == baru) return true;
  t.teks = baru;
  isi.kotor = true;
  return true;
}

/// Pasang pengingat [ingat] di task [taskId], atau lepas kalau null. false
/// kalau task-nya tak ada. Yang berubah hanya kunci `ingat` di `belum.json`:
/// pengingat tak pernah menyentuh teks, status, atau riwayat task.
bool aturIngatTask(IsiTodo isi, String taskId, IngatTodo? ingat) {
  final t = isi.cari(taskId);
  if (t == null) return false;
  if (t.ingat == ingat) return true;
  t.ingat = ingat;
  isi.kotor = true;
  return true;
}

/// Sidik isi satu task, untuk tahu apakah ia berubah sejak sidik diambil.
/// Dipakai tombol Batalkan: pembatalan hanya sah selama task-nya belum
/// disentuh lagi. Task yang tidak ada (null) bersidik teks kosong.
String sidikTask(TodoTask? t) => t == null ? '' : jsonEncode(t.toJson());

// ─────────────────────────── urutan dan semat (B3) ───────────────────────────

/// Pembanding tampilan Daftar.
///
/// 1. Yang tersemat di atas.
/// 2. Yang punya urutan manual ([TodoTask.urut]) sebelum yang belum, menurut
///    urutnya. Task baru belum punya urut, jadi masuk di bawah.
/// 3. Seri: yang tersemat menurut waktu disemat, lalu createdAt, lalu id.
///
/// Tanpa `urut` dan `sematAt` di task mana pun hasilnya sama persis dengan
/// urutan lama (createdAt, lalu id).
int bandingDaftar(TodoTask a, TodoTask b) {
  final pa = a.sematAt != null, pb = b.sematAt != null;
  if (pa != pb) return pa ? -1 : 1;
  final ua = a.urut, ub = b.urut;
  if ((ua == null) != (ub == null)) return ua == null ? 1 : -1;
  if (ua != null && ub != null && ua != ub) return ua.compareTo(ub);
  if (pa) {
    final c = a.sematAt!.compareTo(b.sematAt!);
    if (c != 0) return c;
  }
  final c = a.createdAt.compareTo(b.createdAt);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Semat ([semat] true) atau lepas semat task [taskId]. false kalau task-nya
/// tak ada. Menyemat yang sudah tersemat tidak mengubah waktu sematnya.
///
/// Urut manualnya tidak disentuh: begitu dilepas, task kembali ke tempat
/// urut-nya.
bool sematkan(IsiTodo isi, String taskId, bool semat, {int? at}) {
  final t = isi.cari(taskId);
  if (t == null) return false;
  if (semat) {
    if (t.sematAt != null) return true;
    t.sematAt = at ?? _kini();
  } else {
    if (t.sematAt == null) return true;
    t.sematAt = null;
  }
  isi.kotor = true;
  return true;
}

/// Simpan urutan manual task terbuka. [idUrut] = id task terbuka dalam
/// urutan yang diinginkan.
///
/// Id yang tak dikenal, tertutup, atau kembar diabaikan. Task terbuka yang
/// tak disebut ditaruh di belakang menurut urutan Daftar yang sekarang. Hasil
/// akhirnya dipartisi stabil (yang tersemat tetap di atas, apa pun yang
/// diminta), lalu tiap task terbuka diberi `urut` = indeksnya.
///
/// true kalau ada yang berubah; block ditandai kotor hanya saat itu.
bool aturUrutan(IsiTodo isi, List<String> idUrut) {
  final terbuka = isi.task.where((t) => t.terbuka).toList();
  final peta = <String, TodoTask>{for (final t in terbuka) t.id: t};
  final terpakai = <String>{};
  final urutan = <TodoTask>[];
  for (final id in idUrut) {
    final t = peta[id];
    if (t == null || !terpakai.add(id)) continue;
    urutan.add(t);
  }
  for (final t in urutDaftar(terbuka)) {
    if (terpakai.add(t.id)) urutan.add(t);
  }
  final jadi = [
    for (final t in urutan)
      if (t.sematAt != null) t,
    for (final t in urutan)
      if (t.sematAt == null) t,
  ];
  var berubah = false;
  for (var i = 0; i < jadi.length; i++) {
    if (jadi[i].urut != i) {
      jadi[i].urut = i;
      berubah = true;
    }
  }
  if (berubah) isi.kotor = true;
  return berubah;
}

// ─────────────────────────── pindah antar block (B2) ───────────────────────────

/// Hasil `Store.pindahTask`, dan alasan penolakannya di [periksaPindah].
enum HasilPindah {
  /// Task kini hanya ada di block tujuan, di memori dan di folder.
  berhasil,

  /// Task dengan id itu tidak ada di block mana pun yang terbaca.
  tidakAda,

  /// Tujuan bukan To Do Block aktif yang terbaca, sama dengan asal, atau
  /// sudah punya task ber-id sama.
  tujuanTakSah,

  /// Folder block tujuan gagal ditulis. Task tetap di block asal.
  gagalTulis,

  /// Task di block asal berubah selagi dipindah (dicentang, dihapus,
  /// disunting). Pindahannya dibatalkan; task tetap di block asal.
  berubahDiTengah,
}

/// Block To Do (aktif atau arsip, yang berkasnya terbaca) tempat task
/// [taskId] berada, atau null. Kalau kembar (belum dirapikan), yang pertama
/// menurut order.
Block? blockPemilikTask(AppState s, String taskId) {
  final semua = s.blocks.where((b) => b.type == BlockType.todo).toList()
    ..sort((a, b) {
      final o = a.order.compareTo(b.order);
      return o != 0 ? o : a.id.compareTo(b.id);
    });
  for (final b in semua) {
    final isi = s.todo[b.id];
    if (isi != null && !isi.rusak && isi.cari(taskId) != null) return b;
  }
  return null;
}

/// Boleh tidak task [taskId] dipindah ke block [keBlockId]? null = boleh,
/// selain itu alasannya. Tidak mengubah apa pun.
///
/// Tujuan harus To Do Block AKTIF yang berkasnya terbaca, bukan block
/// asalnya, dan belum punya task ber-id sama: satu task tidak boleh ada di dua
/// block.
HasilPindah? periksaPindah(AppState s, String taskId, String keBlockId) {
  final asal = blockPemilikTask(s, taskId);
  if (asal == null) return HasilPindah.tidakAda;
  final tujuan = s.todoAktif.where((b) => b.id == keBlockId).firstOrNull;
  if (tujuan == null || tujuan.id == asal.id) return HasilPindah.tujuanTakSah;
  final isi = s.todo[tujuan.id];
  if (isi == null || isi.rusak || isi.cari(taskId) != null) {
    return HasilPindah.tujuanTakSah;
  }
  return null;
}

/// Fase 1 pindah block, hanya di memori: sisipkan SALINAN task [taskId] di
/// akhir block [keBlockId], bertanda [PindahTanda]. Task di block asal
/// belum disentuh. null kalau tak sah ([periksaPindah]).
///
/// Salinan membawa statusnya utuh (`terbuka`, `terakhirSelesai`,
/// `jumlahSelesai`, id, teks, createdAt). `urut` dan `sematAt`
/// dikosongkan: di tempat baru task ada di bawah dan tidak tersemat. Riwayat
/// penyelesaiannya (`selesai.json`) TIDAK dipindah; ia tertinggal di block
/// asal.
TodoTask? sisipkanPindahan(
  AppState s,
  String taskId,
  String keBlockId, {
  int? at,
}) {
  if (periksaPindah(s, taskId, keBlockId) != null) return null;
  final asal = blockPemilikTask(s, taskId)!;
  final t = s.todo[asal.id]!.cari(taskId)!;
  final salinan = t._salin()
    ..urut = null
    ..sematAt = null
    ..pindah = PindahTanda(dari: asal.id, at: at ?? _kini());
  final tujuan = s.todo[keBlockId]!;
  tujuan.task.add(salinan);
  tujuan.belumDulu = true;
  tujuan.kotor = true;
  return salinan;
}

/// Fase 2 pindah block, hanya di memori: buang task [taskId] dari block asal
/// [dariBlockId]. false kalau task-nya tak ada di sana, atau kalau ia TIDAK
/// ada di block lain mana pun: melepas satu-satunya salinan berarti
/// menghilangkan task.
bool lepaskanDariAsal(AppState s, String taskId, String dariBlockId) {
  final isi = s.todo[dariBlockId];
  if (isi == null || isi.rusak) return false;
  final t = isi.cari(taskId);
  if (t == null) return false;
  final adaDiTempatLain = s.todo.entries.any(
    (e) =>
        e.key != dariBlockId && !e.value.rusak && e.value.cari(taskId) != null,
  );
  if (!adaDiTempatLain) return false;
  isi.task.remove(t);
  isi.kotor = true;
  return true;
}

// ─────────────────────────── perbaikan saat muat ───────────────────────────

/// Entri [e] mengalahkan task [t] di `belum.json`: task-nya dibuang saat muat.
///
/// Hanya entri yang membawa salinan task (penyelesaian dan penghapusan) yang
/// menang: task itu sudah keluar dari block, dan `belum.json` yang masih
/// memuatnya adalah sisa penulisan yang terputus. Penyelesaian tanpa salinan
/// (riwayat Loop lama) bukan alasan membuang task yang masih ada.
bool entriMengalahkan(TodoTask t, EntriTodo e) =>
    e.taskId == t.id && (e.dihapus || e.task != null);

/// Perbaikan saat muat. Menandai [IsiTodo.kotor] kalau ada yang berubah.
/// Block rusak tidak disentuh.
///
/// 0. Task yang dipindah antar block ([PindahTanda]) lalu aplikasi mati di
///    antara penulisan block tujuan dan block asal: id yang sama ada di dua
///    block. Salinan ber-tanda di tujuan menang (tanda terbaru kalau lebih
///    dari satu), salinan di block asalnya dibuang. Tanda yang id-nya sudah
///    unik dibuang.
/// 1. ID task kembar di seluruh block (urut order, lalu urutan berkas): yang
///    pertama tetap, berikutnya `<id>-<blockId>` (lalu `-2`, `-3`). ID entri
///    kembar dalam satu block: berikutnya `<id>-2` dan seterusnya.
/// 2. Task yang punya entri dengan taskId sama ([entriMengalahkan]): task
///    dibuang (entri menang).
void rapikanSemua(AppState s) {
  final blocks = s.blocks.where((b) => b.type == BlockType.todo).toList()
    ..sort((a, b) {
      final o = a.order.compareTo(b.order);
      return o != 0 ? o : a.id.compareTo(b.id);
    });
  _selesaikanPindahan(s, blocks);
  final dipakai = <String>{};
  final pemilik = <String, String>{};
  for (final b in blocks) {
    final isi = s.todo[b.id];
    if (isi == null || isi.rusak) continue;
    var berubah = false;

    // 1a. id task kembar.
    for (var i = 0; i < isi.task.length; i++) {
      final t = isi.task[i];
      if (dipakai.add(t.id)) {
        pemilik[t.id] = b.id;
        continue;
      }
      final asal = t.id;
      var baru = '$asal-${b.id}';
      for (var n = 2; dipakai.contains(baru); n++) {
        baru = '$asal-${b.id}-$n';
      }
      dipakai.add(baru);
      pemilik[baru] = b.id;
      isi.task[i] = t._salin(id: baru);
      // Riwayat block INI yang menunjuk id lama ikut pindah, kecuali kalau
      // pemilik pertama id itu juga block ini (riwayatnya milik yang pertama).
      if (pemilik[asal] != b.id) {
        for (var k = 0; k < isi.entri.length; k++) {
          final e = isi.entri[k];
          if (e.taskId != asal) continue;
          final salinan = e.task == null
              ? null
              : (Map<String, dynamic>.of(e.task!)..['id'] = baru);
          isi.entri[k] = e._ganti(taskId: baru, task: salinan);
        }
      }
      berubah = true;
    }

    // 1b. id entri kembar.
    final idEntri = <String>{};
    for (var k = 0; k < isi.entri.length; k++) {
      final e = isi.entri[k];
      if (idEntri.add(e.id)) continue;
      var baru = '${e.id}-2';
      for (var n = 3; idEntri.contains(baru); n++) {
        baru = '${e.id}-$n';
      }
      idEntri.add(baru);
      isi.entri[k] = e._ganti(id: baru);
      berubah = true;
    }

    // 2. entri menang atas task di belum.
    final sebelum = isi.task.length;
    isi.task.removeWhere((t) => isi.entri.any((e) => entriMengalahkan(t, e)));
    if (isi.task.length != sebelum) berubah = true;

    if (berubah) isi.kotor = true;
  }
}

/// Langkah 0 [rapikanSemua]: bereskan sisa pindah block yang terputus.
///
/// 0a. Untuk tiap id yang ada di >= 2 block (yang tidak rusak): pemenang =
///     salinan yang punya [PindahTanda] dengan `dari` sama dengan id block
///     SALINAN LAIN dari id itu; kalau lebih dari satu, yang `at`-nya terbesar.
///     Salinan di block `dari` milik pemenang dibuang dan block itu ditandai
///     kotor. Diulang selama masih ada pemenang. Tanpa pemenang tak ada yang
///     dilakukan: kembaran tanpa tanda tetap ditangani langkah 1a.
/// 0b. Task ber-tanda yang id-nya sekarang unik di seluruh block: tandanya
///     dibuang (block ditandai kotor).
void _selesaikanPindahan(AppState s, List<Block> blocks) {
  final per = <String, List<(String, TodoTask)>>{};
  for (final b in blocks) {
    final isi = s.todo[b.id];
    if (isi == null || isi.rusak) continue;
    for (final t in isi.task) {
      per.putIfAbsent(t.id, () => []).add((b.id, t));
    }
  }

  for (final salinan in per.values) {
    while (salinan.length >= 2) {
      final blokAda = {for (final (b, _) in salinan) b};
      (String, TodoTask)? menang;
      for (final (b, t) in salinan) {
        final p = t.pindah;
        if (p == null || p.dari == b || !blokAda.contains(p.dari)) continue;
        if (menang == null || p.at > menang.$2.pindah!.at) menang = (b, t);
      }
      if (menang == null) break;
      final dari = menang.$2.pindah!.dari;
      final buang = salinan.indexWhere((x) => x.$1 == dari);
      s.todo[dari]!.task.remove(salinan[buang].$2);
      s.todo[dari]!.kotor = true;
      salinan.removeAt(buang);
    }
  }

  for (final salinan in per.values) {
    if (salinan.length != 1) continue;
    final (b, t) = salinan.single;
    if (t.pindah == null) continue;
    t.pindah = null;
    s.todo[b]!.kotor = true;
  }
}

// ─────────────────────────── umur dan menganggur ───────────────────────────

/// Selisih hari KALENDER lokal dari [dari] ke [ke], minimal 0. Dihitung di
/// tengah malam UTC, jadi aman jam musim panas.
int hariKalender(DateTime dari, DateTime ke) {
  final n = DateTime.utc(
    ke.year,
    ke.month,
    ke.day,
  ).difference(DateTime.utc(dari.year, dari.month, dari.day)).inDays;
  return n > 0 ? n : 0;
}

DateTime _lokal(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

/// Hari sejak task dibuat.
int umurDibuat(TodoTask t, DateTime kini) =>
    hariKalender(_lokal(t.createdAt), kini);

/// Hari sejak terakhir dikerjakan. Belum pernah = sejak dibuat.
int umurDikerjakan(TodoTask t, DateTime kini) =>
    hariKalender(_lokal(t.terakhirSelesai ?? t.createdAt), kini);

String _hariLalu(int n) => switch (n) {
  0 => 'hari ini',
  1 => 'kemarin',
  _ => '$n hari lalu',
};

/// Baris umur task: "Dibuat 3 hari lalu · terakhir dikerjakan kemarin",
/// atau "Dibuat 3 hari lalu · belum pernah dikerjakan (3 hari)".
String teksUmur(TodoTask t, DateTime kini) {
  final a = umurDibuat(t, kini);
  final b = umurDikerjakan(t, kini);
  if (t.terakhirSelesai != null) {
    return 'Dibuat ${_hariLalu(a)} · terakhir dikerjakan ${_hariLalu(b)}';
  }
  return 'Dibuat ${_hariLalu(a)} · belum pernah dikerjakan ($b hari)';
}

/// Berapa hari task terbuka ini menunggu: sejak terakhir dikerjakan (= sejak
/// dibuat kalau belum pernah).
int lamaMenunggu(TodoTask t, DateTime kini) => umurDikerjakan(t, kini);

/// Task terbuka yang sudah menunggu [ambang] hari atau lebih.
bool menganggur(TodoTask t, DateTime kini, int ambang) =>
    t.terbuka && lamaMenunggu(t, kini) >= ambang;

/// Task terbuka urut Timeline: yang paling lama sejak terakhir dikerjakan di
/// atas, lalu createdAt, lalu id.
List<TodoTask> urutTimeline(Iterable<TodoTask> ts) {
  final out = ts.where((t) => t.terbuka).toList()
    ..sort((a, b) {
      final x = (a.terakhirSelesai ?? a.createdAt).compareTo(
        b.terakhirSelesai ?? b.createdAt,
      );
      if (x != 0) return x;
      final c = a.createdAt.compareTo(b.createdAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  return out;
}

/// Task terbuka urut Daftar ([bandingDaftar]): yang tersemat di atas, lalu
/// urutan manual, lalu urutan tambah (createdAt, lalu id). Tanpa semat dan
/// urutan manual: urutan tambah saja.
List<TodoTask> urutDaftar(Iterable<TodoTask> ts) =>
    ts.where((t) => t.terbuka).toList()..sort(bandingDaftar);

/// Berapa task terbuka di [isi] yang menganggur pada [kini] dengan [ambang].
int jumlahMenganggur(IsiTodo isi, DateTime kini, int ambang) =>
    isi.terbuka.where((t) => menganggur(t, kini, ambang)).length;

/// Task menganggur yang paling lama menunggu menurut [lamaMenunggu], atau
/// null kalau tak ada yang menganggur. Seri: yang lebih dulu di Timeline.
///
TodoTask? palingLamaMenganggur(IsiTodo isi, DateTime kini, int ambang) {
  TodoTask? hasil;
  var lamaHasil = 0;
  for (final t in urutTimeline(isi.task)) {
    if (!menganggur(t, kini, ambang)) continue;
    final lama = lamaMenunggu(t, kini);
    if (hasil == null || lama > lamaHasil) {
      hasil = t;
      lamaHasil = lama;
    }
  }
  return hasil;
}

// ─────────────────────────── lintas block ───────────────────────────

/// Satu task terbuka bersama block pemiliknya, untuk layar yang menampilkan
/// task dari banyak block sekaligus (Koleksi).
typedef TaskDiBlock = ({Block block, TodoTask task});

/// To Do Block aktif yang berkasnya terbaca, urut order. Block rusak tak ikut:
/// isinya tak diketahui, dan tak boleh disentuh.
List<Block> blockTerbaca(AppState s) => [
  for (final b in s.todoAktif)
    if (!s.isiTodo(b.id).rusak) b,
];

/// Jumlah task terbuka di semua To Do Block aktif yang terbaca.
int jumlahTerbukaAktif(AppState s) =>
    blockTerbaca(s).fold(0, (n, b) => n + s.isiTodo(b.id).terbuka.length);

/// Jumlah task menganggur di semua To Do Block aktif yang terbaca, dengan
/// ambang dari Settings.
int jumlahMenganggurAktif(AppState s, DateTime kini) => blockTerbaca(s).fold(
  0,
  (n, b) =>
      n + jumlahMenganggur(s.isiTodo(b.id), kini, s.settings.ambangMenganggur),
);

/// Task yang ditawarkan untuk dicentang langsung dari Koleksi.
///
/// Urutannya: yang menganggur lebih dulu, lalu yang paling lama sejak
/// terakhir dikerjakan (`terakhirSelesai ?? createdAt`, naik), lalu id.
/// Sengaja BUKAN "yang terbaru dulu": task yang baru ditulis masih segar di
/// ingatan dan tak perlu diingatkan; yang sudah lama tergeletak justru yang
/// paling mungkin terlupakan seluruhnya. Aturan menganggurnya sama persis
/// dengan Workspace ([menganggur]).
List<TaskDiBlock> tawaranCeklis(AppState s, DateTime kini, {int maks = 5}) {
  final ambang = s.settings.ambangMenganggur;
  final semua = <TaskDiBlock>[
    for (final b in blockTerbaca(s))
      for (final t in s.isiTodo(b.id).terbuka) (block: b, task: t),
  ];
  semua.sort((a, b) {
    final ma = menganggur(a.task, kini, ambang);
    final mb = menganggur(b.task, kini, ambang);
    if (ma != mb) return ma ? -1 : 1;
    final x = (a.task.terakhirSelesai ?? a.task.createdAt).compareTo(
      b.task.terakhirSelesai ?? b.task.createdAt,
    );
    return x != 0 ? x : a.task.id.compareTo(b.task.id);
  });
  return semua.take(maks).toList();
}

// ─────────────────────────── impor dari berkas ───────────────────────────

/// Hitungan impor untuk satu block tujuan.
class ImporBlock {
  final String nama;

  /// Block ini dibuat oleh impor itu sendiri (nama tujuan tak cocok dengan
  /// To Do Block aktif mana pun).
  final bool baru;

  int taskBaru = 0;
  int penyelesaian = 0;
  int kembar = 0;

  ImporBlock(this.nama, {this.baru = false});
}

/// Rencana atau hasil satu impor To Do ([rencanaImpor], [terapkanImpor]).
class HasilImpor {
  /// Per block tujuan, urut kemunculan pertama di berkas.
  final Map<String, ImporBlock> blocks = {};

  /// Butir tanpa `block` yang belum diberi tujuan. Tidak diterapkan.
  int tanpaTujuan = 0;

  /// Butir yang tujuannya block berkas rusak. Dilewati: block rusak tak
  /// pernah ditulis.
  int diBlockRusak = 0;

  int get taskBaru => blocks.values.fold(0, (n, b) => n + b.taskBaru);
  int get penyelesaian => blocks.values.fold(0, (n, b) => n + b.penyelesaian);
  int get kembar => blocks.values.fold(0, (n, b) => n + b.kembar);

  /// Nama block yang dibuat oleh impor ini.
  List<String> get blockBaru => [
    for (final b in blocks.values)
      if (b.baru) b.nama,
  ];
}

String _normal(String s) => s.trim().toLowerCase();

/// Rencana impor TANPA mengubah [s]: dihitung dengan menerapkan [daftar] ke
/// salinan state, jadi angkanya pasti sama dengan yang nanti diterapkan
/// [terapkanImpor] dengan pilihan yang sama.
HasilImpor rencanaImpor(
  AppState s,
  List<TaskImpor> daftar, {
  String? blockPilihan,
  String? namaBlockBaru,
  int? kini,
}) => terapkanImpor(
  _salinState(s),
  daftar,
  blockPilihan: blockPilihan,
  namaBlockBaru: namaBlockBaru,
  kini: kini,
);

/// Salinan lepas dari [s] beserta isi To Do-nya, untuk [rencanaImpor].
AppState _salinState(AppState s) {
  final c = AppState.fromJson(
    Map<String, dynamic>.from(jsonDecode(jsonEncode(s.toJson())) as Map),
  );
  for (final e in s.todo.entries) {
    final isi = IsiTodo.kosong(e.key)
      ..rusak = e.value.rusak
      ..galat = e.value.galat;
    for (final t in e.value.task) {
      isi.task.add(TodoTask.dariJson(t.toJson())!);
    }
    for (final x in e.value.entri) {
      isi.entri.add(EntriTodo.dariJson(x.toJson())!);
    }
    c.todo[e.key] = isi;
  }
  return c;
}

/// Terapkan impor To Do ke [s]. Tidak menyimpan; pemanggil yang menyimpan.
///
/// Tujuan tiap butir: `block`-nya dicocokkan dengan ID To Do Block aktif,
/// lalu dengan namanya (tanpa beda huruf besar kecil). Tak cocok = block
/// baru bernama itu, dibuat sekali. Butir tanpa `block` masuk ke
/// [blockPilihan] (ID To Do Block aktif), atau ke block baru bernama
/// [namaBlockBaru]; tanpa keduanya ia dihitung [HasilImpor.tanpaTujuan] dan
/// tidak diterapkan.
///
/// * Task yang menunggu: dilewati kalau kembar (task mana pun di block itu
///   yang teksnya sama), selain itu ditambahkan seperti dari layar
///   ([tambahTask]).
/// * `done`: penyelesaian dicatat dengan sumber `impor` pada hari
///   dikerjakannya (tanggal masa depan atau tak terbaca = hari ini). Kembar
///   kalau block itu sudah punya penyelesaian bertekst sama di hari yang
///   sama (dari impor maupun dari layar): dilewati dan dihitung kembar,
///   supaya berkas yang diimpor ulang tak menggandakan hitungan.
HasilImpor terapkanImpor(
  AppState s,
  List<TaskImpor> daftar, {
  String? blockPilihan,
  String? namaBlockBaru,
  int? kini,
}) {
  final jam = kini ?? _kini();
  final hasil = HasilImpor();
  final dibuat = <String, Block>{};

  Block blockBaru(String nama) {
    final kunci = _normal(nama);
    final ada = dibuat[kunci];
    if (ada != null) return ada;
    final b = Block(
      type: BlockType.todo,
      name: nama.trim(),
      order: s.urutanBlockBaru,
    );
    s.blocks.add(b);
    s.todo[b.id] = IsiTodo.kosong(b.id)..kotor = true;
    dibuat[kunci] = b;
    return b;
  }

  Block? cocokkan(String tujuan) {
    final aktif = s.todoAktif;
    for (final b in aktif) {
      if (b.id == tujuan) return b;
    }
    final n = _normal(tujuan);
    for (final b in aktif) {
      if (_normal(b.name) == n) return b;
    }
    return null;
  }

  final pilihan = blockPilihan == null
      ? null
      : s.todoAktif.where((b) => b.id == blockPilihan).firstOrNull;
  final namaBaru = namaBlockBaru?.trim() ?? '';

  for (final butir in daftar) {
    final Block b;
    if (butir.block != null) {
      b =
          cocokkan(butir.block!) ??
          dibuat[_normal(butir.block!)] ??
          blockBaru(butir.block!);
    } else if (pilihan != null) {
      b = pilihan;
    } else if (namaBaru.isNotEmpty) {
      b = blockBaru(namaBaru);
    } else {
      hasil.tanpaTujuan++;
      continue;
    }
    final isi = s.isiTodo(b.id);
    if (isi.rusak) {
      hasil.diBlockRusak++;
      continue;
    }
    final catat = hasil.blocks.putIfAbsent(
      b.id,
      () => ImporBlock(b.name, baru: dibuat.containsValue(b)),
    );

    if (butir.selesai) {
      // Penyelesaian yang sama (teks sama, di hari yang sama, di block yang
      // sama) sudah tercatat: dilewati sebagai kembar. Berkas yang sama
      // diimpor dua kali tak boleh menggandakan "selesai hari ini".
      final hari = _hariSelesaiImpor(s, butir);
      final teks = _normal(butir.teks);
      if (isi.entri.any(
        (e) => e.selesai && e.hari == hari && _normal(e.teks) == teks,
      )) {
        catat.kembar++;
        continue;
      }
      _catatSelesaiImpor(s, isi, butir, jam);
      catat.penyelesaian++;
      continue;
    }
    final teks = _normal(butir.teks);
    final kembar = isi.task.any((t) => _normal(t.teks) == teks);
    if (kembar) {
      catat.kembar++;
      continue;
    }
    tambahTask(isi, teks: butir.teks, kini: jam);
    catat.taskBaru++;
  }
  return hasil;
}

/// Hari tempat penyelesaian dari impor dicatat: `tanggal` butir kalau sah dan
/// tidak melewati hari ini, selain itu hari ini.
String _hariSelesaiImpor(AppState s, TaskImpor butir) {
  final tgl = butir.tanggal;
  return tgl != null && tanggalSah(tgl) && tgl.compareTo(s.tanggal) <= 0
      ? tgl
      : s.tanggal;
}

/// Satu penyelesaian dari impor (`done`).
void _catatSelesaiImpor(AppState s, IsiTodo isi, TaskImpor butir, int kini) {
  final hari = _hariSelesaiImpor(s, butir);
  final d = DateTime.parse(hari);
  final at = hari == s.tanggal
      ? kini
      : DateTime(d.year, d.month, d.day, 12).millisecondsSinceEpoch;
  final t = TodoTask(
    id: idBaru(isi),
    teks: butir.teks.trim(),
    jenis: JenisTask.once,
    createdAt: at,
  );
  isi.entri.add(
    EntriTodo(
      id: idBaru(isi),
      status: statusSelesai,
      taskId: t.id,
      teks: t.teks,
      jenis: JenisTask.once,
      at: at,
      hari: hari,
      task: t.toJson(),
      sumber: 'impor',
    ),
  );
  isi.kotor = true;
}
