import 'dart:convert';

import 'models.dart';

/// Impor task To Do dari JSON, atau dari teks biasa.
///
/// ## Kenapa terpisah dari `ContentPool.imporJson`
///
/// Quote dan FYI adalah **isi bacaan**: hidup di berkasnya sendiri, tak punya
/// status, dan tak pernah menyentuh keadaan aplikasi. Tugas adalah **data
/// kerja**: tinggal di [AppState], dan punya status yang berubah.
///
/// ## Apa yang diterima
///
/// Longgar dengan sengaja. Berkas yang ditolak karena satu tanda kurung akan
/// membuat orang berhenti memakai fitur ini sama sekali.
///
/// **Task To Do** (lihat [ImporData.taskTodo]) — semuanya sah:
/// ```json
/// { "todo": [ {"text": "Piket", "block": "Rumah"} ] }
/// [ {"text": "Cuci baju"}, "Bersihkan rumput" ]
/// ```
/// ```
/// Cuci baju
/// Bersihkan rumput kandang
/// ```
/// Gudang tujuan sebuah berkas impor.
enum JenisImpor {
  todo,
  quote,
  fyi,

  /// Terbaca, tapi tak bisa dipastikan tujuannya. Bukan kegagalan — ini
  /// keadaan yang wajar untuk daftar teks polos, dan jawabannya bukan menebak
  /// melainkan bertanya.
  takJelas,
}

extension JenisImporX on JenisImpor {
  String get label => switch (this) {
    JenisImpor.todo => 'To Do',
    JenisImpor.quote => 'Quote',
    JenisImpor.fyi => 'FYI',
    JenisImpor.takJelas => 'Belum jelas',
  };
}

class ImporData {
  /// Apa yang dikenali dari sebuah berkas.
  static const kunciTodo = 'todo';

  /// Tebak berkas ini untuk gudang yang mana.
  ///
  /// Dipakai saat berkas dibagikan dari aplikasi lain (WhatsApp, file
  /// manager), ketika tak ada layar yang sudah menentukan tujuannya.
  ///
  /// Urutannya dari yang PALING pasti ke yang paling samar, dan berhenti di
  /// [JenisImpor.takJelas] alih-alih menebak begitu petunjuknya habis. Menebak
  /// salah di sini berarti puluhan baris masuk ke gudang yang keliru, dan
  /// membersihkannya jauh lebih mahal daripada satu ketukan menjawab.
  ///
  /// [namaBerkas] dipakai sebagai petunjuk TERAKHIR, bukan pertama: nama bisa
  /// dipilih sembarangan, sedangkan bentuk isinya tidak.
  static JenisImpor tebak(String raw, {String? namaBerkas}) {
    final t = raw.trim();
    if (t.isEmpty) return JenisImpor.takJelas;

    // 1. Kunci pembungkus — penanda paling tegas yang ada.
    if (t.startsWith('{')) {
      try {
        final obj = Map<String, dynamic>.from(jsonDecode(t) as Map);
        if (obj[kunciTodo] is List) return JenisImpor.todo;
        if (obj['quotes'] is List) return JenisImpor.quote;
        if (obj['items'] is List) return JenisImpor.fyi;
      } catch (_) {
        return JenisImpor.takJelas;
      }
    }

    // 2. Bentuk isi entri pertama yang berupa objek.
    if (t.startsWith('[') || t.startsWith('{')) {
      try {
        final isi = jsonDecode(t);
        final arr = isi is List
            ? isi
            : (Map<String, dynamic>.from(isi as Map)['data'] as List? ??
                  const []);
        for (final e in arr) {
          if (e is! Map) continue;
          if (e.containsKey('title')) return JenisImpor.fyi;
          // Kunci To Do Block (Workspace v2) dan kunci tugas sejak 3.9.0.
          if (const [
            'jenis',
            'frekuensi',
            'frequency',
            'block',
            'blok',
            'prioritas',
            'tanggal',
          ].any(e.containsKey)) {
            return JenisImpor.todo;
          }
          // 'text' telanjang dipakai Quote DAN To Do — tak cukup untuk
          // memutuskan apa pun sendirian.
          break;
        }
      } catch (_) {
        return JenisImpor.takJelas;
      }
    }

    // 3. Nama berkas, kalau ada. Petunjuk paling lemah, jadi paling akhir.
    final n = namaBerkas?.toLowerCase() ?? '';
    if (n.contains('todo') || n.contains('tugas')) return JenisImpor.todo;
    if (n.contains('quote') || n.contains('kutipan')) return JenisImpor.quote;
    if (n.contains('fyi')) return JenisImpor.fyi;

    return JenisImpor.takJelas;
  }

  /// Berapa entri yang akan masuk kalau berkas ini diimpor sebagai [jenis].
  ///
  /// Melempar String yang bisa ditampilkan kalau isinya tak terbaca — dipakai
  /// layar konfirmasi untuk menunjukkan jumlahnya SEBELUM apa pun berubah.
  static int hitung(String raw, JenisImpor jenis) => switch (jenis) {
    JenisImpor.todo => taskTodo(raw).length,
    _ => throw 'Jenis ini diimpor lewat halaman Koleksi.',
  };

  /// Baca daftar task untuk To Do Block (Workspace v2). Melempar String yang
  /// bisa langsung ditampilkan kalau berkasnya kosong, rusak, atau tak berisi
  /// satu task pun.
  ///
  /// Bentuk berkasnya sama dengan sejak 3.9.0 (objek berkunci `todo`,
  /// `items`, atau `data`, daftar JSON, atau teks satu baris satu task),
  /// ditambah satu kunci opsional per butir:
  ///
  /// * `block` / `blok`: ID atau nama To Do Block tujuan. Tidak ada = dipilih
  ///   di layar impor.
  ///
  /// `done` / `selesai` bernilai true berarti penyelesaian yang dicatat, dan
  /// `tanggal` / `date` hanya dipakai bersamanya: hari task itu dikerjakan.
  /// `jenis`, `frekuensi` (milik Loop yang sudah dihapus), `prioritas`, `id`,
  /// dan kunci berawalan garis bawah diabaikan: butirnya tetap diimpor sebagai
  /// task biasa.
  static List<TaskImpor> taskTodo(String raw) {
    final arr = _daftar(raw, kunciTodo);
    final out = <TaskImpor>[];
    for (final e in arr) {
      if (e is String) {
        final t = e.trim();
        if (t.isNotEmpty) out.add(TaskImpor(teks: t));
        continue;
      }
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e);
      final teks = ((m['text'] ?? m['teks'] ?? '') as Object).toString().trim();
      if (teks.isEmpty) continue;
      final b = m['block'] ?? m['blok'];
      final block = b == null ? '' : b.toString().trim();
      final v = m['done'] ?? m['selesai'];
      final selesai =
          v == true ||
          v == 1 ||
          (v is String &&
              (v.trim().toLowerCase() == 'true' || v.trim() == '1'));
      final tanggal = _tanggal(m['tanggal'] ?? m['date']);
      out.add(
        TaskImpor(
          teks: teks,
          block: block.isEmpty ? null : block,
          selesai: selesai,
          tanggal: selesai ? tanggal : null,
        ),
      );
    }
    if (out.isEmpty) throw 'Tak ada task yang bisa dibaca dari berkas ini.';
    return out;
  }

  // ── bagian dalam ────────────────────────────────────────────────────────

  /// Mengeluarkan daftar mentah dari salah satu dari tiga bentuk yang diterima.
  static List<dynamic> _daftar(String raw, String kunci) {
    final t = raw.trim();
    if (t.isEmpty) throw 'Berkasnya kosong.';

    if (t.startsWith('{')) {
      final Map<String, dynamic> obj;
      try {
        obj = Map<String, dynamic>.from(jsonDecode(t) as Map);
      } catch (_) {
        throw 'JSON-nya tak utuh. Periksa tanda kurung dan komanya.';
      }
      final isi = obj[kunci] ?? obj['items'] ?? obj['data'];
      if (isi is! List) {
        throw 'JSON tak dikenali. Diharapkan kunci "$kunci" berisi daftar.';
      }
      return isi;
    }

    if (t.startsWith('[')) {
      try {
        return jsonDecode(t) as List;
      } catch (_) {
        throw 'JSON-nya tak utuh. Periksa tanda kurung dan komanya.';
      }
    }

    // Teks biasa: satu baris satu entri. Baris kosong dan penanda daftar
    // markdown ("- ", "* ", "1. ") dibuang, supaya menempel dari catatan mana
    // pun langsung bekerja.
    return raw
        .split('\n')
        .map(
          (e) => e.replaceFirst(RegExp(r'^\s*(?:[-*•]|\d+[.)])\s+'), '').trim(),
        )
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// Tanggal YYYY-MM-DD. Yang tak berbentuk tanggal diabaikan, bukan ditolak —
  /// satu tanggal salah ketik tak boleh membatalkan seluruh berkas.
  static String? _tanggal(Object? v) {
    final s = v?.toString().trim();
    if (s == null || s.isEmpty) return null;
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return null;
    return DateTime.tryParse(s) == null ? null : s;
  }
}

/// Satu butir impor untuk To Do Block (lihat [ImporData.taskTodo]).
///
/// Belum menyentuh apa pun: ia baru menjadi task atau penyelesaian lewat
/// `terapkanImpor` di todo.dart, sesudah rencananya dilihat di layar impor.
class TaskImpor {
  final String teks;

  /// ID atau nama To Do Block tujuan, atau null kalau dipilih di layar.
  final String? block;

  /// true = penyelesaian yang dicatat, bukan task yang menunggu.
  final bool selesai;

  /// Hari dikerjakan (YYYY-MM-DD), hanya bersama [selesai].
  final String? tanggal;

  const TaskImpor({
    required this.teks,
    this.block,
    this.selesai = false,
    this.tanggal,
  });
}
