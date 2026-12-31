/// Pembaruan data Workspace ke skema 2 (To Do Block per folder).
///
/// [migrasikan] adalah FUNGSI MURNI: menerima isi `state.json` lama yang
/// sudah dibaca, mengembalikan semua yang perlu ditulis, dan tidak menyentuh
/// disk sama sekali. Yang menulis, dengan urutan yang aman, adalah
/// `Store.load` lewat `_migrasiWorkspace`. Dipisah begini supaya hasil
/// migrasi bisa diuji tanpa berkas, dan supaya percobaan ulang sesudah gagal
/// menghasilkan isi yang sama persis: tidak ada yang acak di sini.
///
/// Aturan yang mengikat: TIDAK ADA DATA LAMA YANG DIBUANG. Yang tidak lagi
/// punya tempat di Workspace masuk ke `Data/Arsip-lama/<waktu>/`:
///
/// * `state-sebelum-migrasi.json`: salinan utuh state lama, byte demi byte;
/// * `pool-lama.json`: tugas Pool yang tidak dipakai To Do Block aktif mana
///   pun ([HasilMigrasi.poolLama]);
/// * `blocks-lama.json`: block jenis lain, dan bentuk asli setiap To Do
///   Block sebelum dirampingkan ([HasilMigrasi.blocksLama]).
library;

import 'models.dart';
import 'todo.dart';

/// Semua yang dihasilkan satu migrasi.
class HasilMigrasi {
  /// Isi `state.json` baru: `skemaWorkspace: 2`, To Do Block ramping, block
  /// financial persis seperti semula, tanpa `pool`.
  final Map<String, dynamic> state;

  /// Isi folder tiap To Do Block (aktif dan arsip), urut order block.
  final List<IsiTodo> todo;

  /// Isi `pool-lama.json`.
  final Map<String, dynamic> poolLama;

  /// Isi `blocks-lama.json`.
  final Map<String, dynamic> blocksLama;

  const HasilMigrasi({
    required this.state,
    required this.todo,
    required this.poolLama,
    required this.blocksLama,
  });
}

/// Pembaca tugas Pool lama. Privat dan hanya dipakai migrasi: sesudah skema
/// 2, Pool global tidak ada lagi.
class _TugasLama {
  final Map<String, dynamic> mentah;
  final String? id;
  final String teks;
  final bool selesai;
  final int? createdAt;
  final int? selesaiAt;

  _TugasLama(this.mentah)
    : id = mentah['id'] is String && (mentah['id'] as String).isNotEmpty
          ? mentah['id'] as String
          : null,
      teks = mentah['text'] is String ? mentah['text'] as String : '',
      selesai = mentah['selesai'] == true,
      createdAt = mentah['createdAt'] is num
          ? (mentah['createdAt'] as num).toInt()
          : null,
      selesaiAt = mentah['selesaiAt'] is num
          ? (mentah['selesaiAt'] as num).toInt()
          : null;
}

/// Satu To Do Block lama yang sedang dimigrasikan.
class _BlokLama {
  final int indeks;
  final String id;
  final int order;
  final bool aktif;
  final List<String> rujukan;
  final IsiTodo isi;

  _BlokLama(this.indeks, this.id, this.order, this.aktif, this.rujukan)
    : isi = IsiTodo.kosong(id);
}

/// Waktu [ms] dalam bentuk ISO lokal tanpa zona, mis. `2026-10-05T07:12:03.000`.
String _iso(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String();

/// Id tugas Pool yang dirujuk satu block lama: `poolIds`, atau untuk block
/// To Do sangat lama, `note` yang berisi id dipisah koma. Yang kembar dibuang
/// (yang pertama dipakai).
List<String> _rujukanDari(Map<String, dynamic> m) {
  final Iterable<String> mentah;
  final p = m['poolIds'], note = m['note'];
  if (p != null) {
    mentah = p is List ? p.map((e) => e.toString()) : const <String>[];
  } else if (note is String && note.isNotEmpty) {
    mentah = note.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty);
  } else {
    mentah = const <String>[];
  }
  final out = <String>[];
  for (final id in mentah) {
    if (!out.contains(id)) out.add(id);
  }
  return out;
}

/// Migrasikan state lama [j] (skema < 2). Murni dan deterministik:
/// [kini] (milidetik) hanya dipakai untuk cap `dibuat` berkas arsip dan
/// untuk createdAt yang tak tercatat di data lama.
///
/// Aturan lengkapnya di rancangan Workspace v2 bagian 9.3. Ringkasnya:
/// * To Do Block aktif: task Once dari tugas Pool yang dirujuknya (id dan
///   createdAt tetap). Tugas yang dirujuk beberapa block disalin per block;
///   block pertama memakai id asli, berikutnya `<poolId>-<blockId>`.
/// * Tugas Pool selesai yang dirujuk: satu entri `selesai` (sumber migrasi)
///   di block perujuk pertama saja, supaya hitungan harinya tidak ganda.
/// * Tugas Pool yang tidak dirujuk To Do Block AKTIF: ke `pool-lama.json`.
/// * Block jenis lain: ke `blocks-lama.json`. Block financial tetap.
HasilMigrasi migrasikan(Map<String, dynamic> j, {required int kini}) {
  final tanggal = j['tanggal'] is String && (j['tanggal'] as String).isNotEmpty
      ? j['tanggal'] as String
      : tanggalDariMs(kini);
  final dibuat = _iso(kini);

  // ── Pool: yang pertama untuk tiap id adalah tugasnya ──
  final poolMentah = j['pool'] is List ? j['pool'] as List : const [];
  final pool = <String, _TugasLama>{};
  final poolUrut = <(_TugasLama, bool)>[]; // (tugas, yang pertama untuk id-nya)
  for (final p in poolMentah) {
    if (p is! Map) continue;
    final t = _TugasLama(Map<String, dynamic>.from(p));
    final pertama = t.id != null && !pool.containsKey(t.id);
    if (pertama) pool[t.id!] = t;
    poolUrut.add((t, pertama));
  }

  // ── Block: dipilah ──
  final blocksMentah = j['blocks'] is List ? j['blocks'] as List : const [];
  final blocksBaru = <Object?>[];
  final blocksLain = <Object?>[];
  final todoAsli = <Object?>[];
  final todoBlok = <_BlokLama>[];
  final idBlok = <String>{};
  for (var i = 0; i < blocksMentah.length; i++) {
    final b = blocksMentah[i];
    if (b is! Map) {
      blocksLain.add(b);
      continue;
    }
    final m = Map<String, dynamic>.from(b);
    if (m['type'] == 'financial') {
      blocksBaru.add(m);
      continue;
    }
    if (m['type'] != 'todo') {
      blocksLain.add(m);
      continue;
    }
    todoAsli.add(m);
    final asal = m['id'] is String && (m['id'] as String).isNotEmpty
        ? m['id'] as String
        : 'blok-$i';
    var id = asal;
    for (var n = 2; idBlok.contains(id); n++) {
      id = '$asal-$n';
    }
    idBlok.add(id);
    final order = m['order'] is num ? (m['order'] as num).toInt() : 0;
    final arsip = m['archivedAt'] is num
        ? (m['archivedAt'] as num).toInt()
        : null;
    blocksBaru.add({
      'id': id,
      'type': 'todo',
      'name': m['name'] is String ? m['name'] : '',
      'order': order,
      'createdAt': m['createdAt'] is num
          ? (m['createdAt'] as num).toInt()
          : kini,
      'archivedAt': ?arsip,
    });
    todoBlok.add(
      _BlokLama(i, id, order, arsip == null, [
        for (final r in _rujukanDari(m))
          if (pool.containsKey(r)) r,
      ]),
    );
  }

  // ── Task per block, urut order lalu urutan di blocks ──
  final urut = [...todoBlok]
    ..sort((a, b) {
      final o = a.order.compareTo(b.order);
      return o != 0 ? o : a.indeks.compareTo(b.indeks);
    });
  final dirujuk = <String>{
    for (final b in urut)
      if (b.aktif) ...b.rujukan,
  };
  final idTerpakai = <String>{...pool.keys};
  final aslinyaDipakai = <String>{};
  final selesaiDicatat = <String>{};
  for (final b in urut) {
    if (!b.aktif) continue;
    for (final pid in b.rujukan) {
      final p = pool[pid]!;
      final dibuatAt = p.createdAt ?? kini;
      if (p.selesai) {
        if (!selesaiDicatat.add(pid)) continue;
        final at = p.selesaiAt ?? dibuatAt;
        b.isi.entri.add(
          EntriTodo(
            id: 'm-$pid',
            status: statusSelesai,
            taskId: pid,
            teks: p.teks,
            jenis: JenisTask.once,
            at: at,
            hari: p.selesaiAt != null ? tanggalDariMs(p.selesaiAt!) : tanggal,
            task: {
              'id': pid,
              'teks': p.teks,
              'jenis': 'once',
              'createdAt': dibuatAt,
              'terbuka': true,
              'jumlahSelesai': 0,
            },
            sumber: 'migrasi',
          ),
        );
        continue;
      }
      var id = pid;
      if (!aslinyaDipakai.add(pid)) {
        final dasar = '$pid-${b.id}';
        id = dasar;
        for (var n = 2; idTerpakai.contains(id); n++) {
          id = '$dasar-$n';
        }
        idTerpakai.add(id);
      }
      b.isi.task.add(
        TodoTask(
          id: id,
          teks: p.teks,
          jenis: JenisTask.once,
          createdAt: dibuatAt,
          terbuka: true,
        ),
      );
    }
  }

  // ── Pool yang tidak dirujuk To Do Block aktif ──
  final poolTodo = <Map<String, dynamic>>[];
  final poolSelesai = <Map<String, dynamic>>[];
  for (final (t, pertama) in poolUrut) {
    if (pertama && dirujuk.contains(t.id)) continue;
    (t.selesai ? poolSelesai : poolTodo).add(t.mentah);
  }

  final state = <String, dynamic>{
    for (final e in j.entries)
      if (e.key != 'pool' && e.key != 'blocks') e.key: e.value,
    'skemaWorkspace': 2,
    'blocks': blocksBaru,
  };

  return HasilMigrasi(
    state: state,
    todo: [for (final b in urut) b.isi],
    poolLama: {
      'format': 'pdr-pool-lama',
      'versi': 1,
      'dibuat': dibuat,
      '_keterangan':
          'Task To Do Pool yang tidak dipakai To Do Block mana pun '
          'saat Workspace diperbarui. Bagian todo bisa dimasukkan lagi lewat '
          'tombol Impor di halaman Koleksi. Bagian sudahSelesai hanya '
          'catatan.',
      'todo': poolTodo,
      'sudahSelesai': poolSelesai,
    },
    blocksLama: {
      'format': 'pdr-blocks-lama',
      'versi': 1,
      'dibuat': dibuat,
      'tanggalPdr': tanggal,
      'blocks': blocksLain,
      'todoAsli': todoAsli,
    },
  );
}

/// Nama folder arsip dari waktu [t]: `YYYY-MM-DD HH.mm.ss`.
String capArsip(DateTime t) {
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${tanggalKunci(t)} ${d2(t.hour)}.${d2(t.minute)}.${d2(t.second)}';
}

/// Isi `README.txt` folder arsip pembaruan Workspace. Baris `todo-tergeser`
/// dan `todo-sebelum-pulih` hanya ditulis kalau foldernya memang ada.
String readmeArsip(
  String cap, {
  bool tergeser = false,
  bool sebelumPulih = false,
}) =>
    'Arsip data lama Personal Daily Record\n'
    'Dibuat otomatis pada $cap saat Workspace diperbarui.\n'
    '\n'
    'Isi folder ini:\n'
    '- state-sebelum-migrasi.json: salinan utuh state.json persis sebelum\n'
    '  pembaruan. Semua data lama ada di sini.\n'
    '- pool-lama.json: task To Do Pool yang tidak dipakai To Do Block mana pun.\n'
    '  Bagian "todo" berisi yang belum selesai dan bisa dimasukkan lagi lewat\n'
    '  tombol Impor di halaman Koleksi. Bagian "sudahSelesai" hanya catatan.\n'
    '- blocks-lama.json: block jenis lain (Checklist, Note, Hybrid, Schedule)\n'
    '  yang tidak lagi tampil di Workspace, dan bentuk asli setiap To Do Block\n'
    '  sebelum diperbarui.\n'
    '${tergeser ? '- todo-tergeser/: folder Data/Todo yang sudah ada sebelum pembaruan,\n'
              '  dipindah ke sini supaya tidak tertimpa.\n' : ''}'
    '${sebelumPulih ? '- todo-sebelum-pulih/: folder Data/Todo sebelum cadangan dipulihkan.\n' : ''}'
    '\n'
    'Aplikasi tidak pernah membaca atau mengubah folder ini. Hanya tombol\n'
    'Bersihkan file lama di Settings yang bisa menghapusnya, sesudah kamu\n'
    'mengetik RESET. Kamu boleh menyimpannya, memindahkannya, atau\n'
    'menghapusnya sendiri lewat file manager kapan saja.\n';

/// Isi `README.txt` folder arsip yang dibuat saat cadangan dipulihkan: apa
/// pun yang ada di HP dan akan diganti isi cadangan disimpan ke sini dulu,
/// tak pernah ditimpa atau dihapus. Ditulis saat folder dibuat, jadi
/// menyebut semua yang MUNGKIN ada.
String readmeSebelumPulih(String cap) =>
    'Arsip data lama Personal Daily Record\n'
    'Dibuat otomatis pada $cap saat cadangan dipulihkan.\n'
    '\n'
    'Isi folder ini (hanya yang memang ada saat itu):\n'
    '- state-sebelum-pulih.json: salinan utuh state.json persis sebelum\n'
    '  cadangan dipulihkan. Semua data aplikasi saat itu ada di sini,\n'
    '  kecuali task To Do Block dan snapshot harian.\n'
    '- todo-sebelum-pulih/: folder Data/Todo persis sebelum cadangan\n'
    '  dipulihkan. Task To Do Block yang ada di HP saat itu tersimpan utuh\n'
    '  di sini.\n'
    '- snapshot-sebelum-pulih/: snapshot harian di HP yang diganti snapshot\n'
    '  bertanggal sama dari cadangan.\n'
    '- koleksi-sebelum-pulih/: folder Data/Koleksi persis sebelum cadangan\n'
    '  dipulihkan (daftar buatan, warna, pengingat, dan tampilan Workspace).\n'
    '- bawaan-sebelum-pulih/: quote.txt, fyi.txt, dan afirmasi.txt (Quote,\n'
    '  FYI, Self Affirmation) di HP sebelum cadangan dipulihkan.\n'
    '- todo-dari-cadangan/, snapshot-dari-cadangan/, koleksi-dari-cadangan/,\n'
    '  dan bawaan-dari-cadangan/: hanya ada kalau pemulihan gagal di tengah\n'
    '  jalan. Isinya bagian cadangan yang sempat tertulis lalu disingkirkan\n'
    '  lagi, supaya data di HP kembali seperti sebelum pemulihan.\n'
    '\n'
    'Aplikasi tidak pernah membaca atau mengubah folder ini. Hanya tombol\n'
    'Bersihkan file lama di Settings yang bisa menghapusnya, sesudah kamu\n'
    'mengetik RESET. Kamu boleh menyimpannya, memindahkannya, atau\n'
    'menghapusnya sendiri lewat file manager kapan saja.\n';

/// Isi `README.txt` folder arsip untuk `state.json` yang tidak terbaca.
String readmeStateRusak(String cap) =>
    'Arsip data lama Personal Daily Record\n'
    'Dibuat otomatis pada $cap saat state.json tidak terbaca.\n'
    '\n'
    'Isi folder ini:\n'
    '- state-rusak.json: salinan utuh state.json yang tidak terbaca saat\n'
    '  aplikasi dibuka. Aplikasi mulai lagi dari keadaan kosong.\n'
    '\n'
    'Aplikasi tidak pernah membaca atau mengubah folder ini. Hanya tombol\n'
    'Bersihkan file lama di Settings yang bisa menghapusnya, sesudah kamu\n'
    'mengetik RESET. Kamu boleh menyimpannya, memindahkannya, atau\n'
    'menghapusnya sendiri lewat file manager kapan saja.\n';
