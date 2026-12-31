import 'money.dart';

/// Hasil pembacaan satu baris catatan.
class BarisHitung {
  final int nomor;
  final String teks;

  /// Nilai baris ini, atau null kalau tak ada angka yang bisa dibaca.
  final num? nilai;

  /// Baris ini ikut dijumlahkan ke total?
  final bool ikutTotal;

  const BarisHitung({
    required this.nomor,
    required this.teks,
    this.nilai,
    this.ikutTotal = true,
  });

  bool get adaNilai => nilai != null;
}

/// Hasil pembacaan seluruh catatan.
class HasilHitung {
  final List<BarisHitung> baris;
  final num total;

  const HasilHitung(this.baris, this.total);

  /// Baris yang benar-benar menghasilkan angka — yang ditampilkan di pita.
  List<BarisHitung> get berangka => baris.where((e) => e.adaNilai).toList();

  bool get adaHitungan => berangka.isNotEmpty;
}

/// Pembaca hitungan di dalam catatan biasa.
///
/// ## Kenapa ada
///
/// HP sudah punya kalkulator, dan menirunya tak ada gunanya. Yang tidak dimiliki
/// HP adalah tempat untuk menulis "belanja 25rb, bensin 30k, parkir 5000" dalam
/// bahasa sendiri dan langsung tahu jumlahnya — tanpa memindahkan angkanya satu
/// per satu ke aplikasi lain, dan tanpa kehilangan keterangan di sebelah tiap
/// angka. Kalkulator melupakan apa yang dihitung begitu hasilnya keluar; catatan
/// ini mengingatnya.
///
/// ## Aturannya
///
/// - **Kata diabaikan.** "belanja 25rb + bensin 30k" dibaca sebagai 25000+30000.
///   Kata itu keterangan bagi manusia, bukan bagi mesin.
/// - **Satuan sehari-hari dimengerti** — rb, k, jt, juta, miliar — lewat
///   [Money], parser yang sama yang dipakai form Catat transaksi. Satu tempat, satu
///   aturan; dua parser yang berbeda pasti tak sepakat suatu hari.
/// - **Baris berawalan `#` adalah judul**, tidak dihitung dan tidak dijumlahkan.
/// - **Baris berawalan `=`** memaksa dihitung sebagai rumus murni, berguna kalau
///   angkanya kebetulan menempel di kata.
/// - **Total** adalah jumlah seluruh baris yang berangka. Baris yang diawali
///   tanda kurung siku `[...]` sengaja dikecualikan — tempat menaruh angka
///   pembanding tanpa mengotori jumlah.
class Hitung {
  /// Baca seluruh isi catatan.
  static HasilHitung baca(String isi) {
    final baris = <BarisHitung>[];
    num total = 0;

    final semua = isi.split('\n');
    for (var i = 0; i < semua.length; i++) {
      final mentah = semua[i];
      final t = mentah.trim();

      if (t.isEmpty || t.startsWith('#')) {
        baris.add(BarisHitung(nomor: i, teks: mentah, ikutTotal: false));
        continue;
      }

      final dikecualikan = t.startsWith('[');
      final nilai = bacaBaris(t);

      baris.add(BarisHitung(
        nomor: i,
        teks: mentah,
        nilai: nilai,
        ikutTotal: nilai != null && !dikecualikan,
      ));

      if (nilai != null && !dikecualikan) total += nilai;
    }

    return HasilHitung(baris, total);
  }

  /// Baca satu baris jadi angka, atau null kalau tak ada yang bisa dibaca.
  static num? bacaBaris(String baris) {
    var t = baris.trim();
    if (t.startsWith('=')) t = t.substring(1);
    if (t.startsWith('[')) {
      t = t.replaceAll('[', '').replaceAll(']', '');
    }
    // Sebagian orang menutup baris dengan "= 55000" hasil hitungannya sendiri.
    // Yang dibaca bagian KIRI-nya; kanan adalah jawaban lama yang mungkin sudah
    // basi, dan mempercayainya berarti menampilkan angka yang salah.
    final samaDengan = t.indexOf('=');
    if (samaDengan > 0) t = t.substring(0, samaDengan);

    final token = _pisah(t);
    if (token.isEmpty) return null;
    if (!token.any((e) => e.jenis == _Jenis.angka)) return null;

    try {
      final p = _Pembaca(token);
      final hasil = p.ekspresi();
      // Sisa token yang tak termakan berarti barisnya tak benar-benar dimengerti.
      // Lebih baik menampilkan angka pertama apa adanya daripada hasil separuh
      // rumus yang terlihat meyakinkan tapi salah.
      if (!p.habis) {
        final pertama = token.firstWhere((e) => e.jenis == _Jenis.angka);
        return pertama.nilai;
      }
      if (hasil.isNaN || hasil.isInfinite) return null;
      return _rapikan(hasil);
    } catch (_) {
      return null;
    }
  }

  /// Buang ekor desimal yang tak berarti: 55000.0 jadi 55000.
  static num _rapikan(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e15) return v.round();
    // Dua angka di belakang koma sudah cukup untuk uang, dan lebih dari itu
    // cuma memamerkan galat pembulatan biner.
    return double.parse(v.toStringAsFixed(2));
  }

  /// Format hasil untuk ditampilkan.
  static String tampil(num v) {
    if (v is int || v == v.roundToDouble()) return Money.penuh(v.round());
    return v.toStringAsFixed(2).replaceAll('.', ',');
  }

  // ── pemisah token ───────────────────────────────────────────────────────

  /// Ubah baris jadi deretan token, MEMBUANG kata-kata yang bukan angka.
  ///
  /// Di sinilah "kata diabaikan" benar-benar terjadi. Yang lolos hanya angka
  /// (beserta satuannya) dan tanda hitung.
  static List<_Token> _pisah(String s) {
    final out = <_Token>[];
    final t = s.toLowerCase();
    var i = 0;

    while (i < t.length) {
      final c = t[i];

      if (c.trim().isEmpty) {
        i++;
        continue;
      }

      // Tanda hitung.
      const tanda = {'+', '-', '*', '/', 'x', '(', ')', '%', ':'};
      if (tanda.contains(c)) {
        // 'x' dan ':' hanya berarti kali/bagi kalau BERDIRI SENDIRI. Tanpa
        // syarat itu, kata "kotak" ikut terpotong jadi operator di tengahnya.
        if ((c == 'x' || c == ':') && !_sendirian(t, i)) {
          i = _lompatiKata(t, i);
          continue;
        }
        out.add(_Token.tanda(c == 'x' ? '*' : (c == ':' ? '/' : c)));
        i++;
        continue;
      }

      // Angka — beserta satuan yang menempel di belakangnya.
      if (_angka(c)) {
        final mulai = i;
        while (i < t.length && (_angka(t[i]) || t[i] == '.' || t[i] == ',')) {
          i++;
        }
        // Satuan boleh berjarak satu spasi: "1 juta" sama dengan "1juta".
        var j = i;
        while (j < t.length && t[j] == ' ') {
          j++;
        }
        final satuanMulai = j;
        while (j < t.length && _huruf(t[j])) {
          j++;
        }
        final kata = t.substring(satuanMulai, j);
        final calon = t.substring(mulai, i) + kata;

        final n = Money.parseOne(calon);
        if (kata.isNotEmpty && n != null && n != Money.parseOne(t.substring(mulai, i))) {
          // Kata di belakangnya memang satuan (mengubah nilainya) — ikut dimakan.
          out.add(_Token.angka(n));
          i = j;
        } else {
          final polos = Money.parseOne(t.substring(mulai, i));
          if (polos == null) return const [];
          out.add(_Token.angka(polos));
        }
        continue;
      }

      // Sisanya kata biasa: keterangan bagi manusia, dilewati.
      i = _lompatiKata(t, i);
    }

    return out;
  }

  static bool _angka(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  static bool _huruf(String c) {
    final k = c.codeUnitAt(0);
    return k >= 97 && k <= 122;
  }

  /// Karakter di posisi [i] berdiri sendiri sebagai kata?
  static bool _sendirian(String t, int i) {
    final kiri = i == 0 || !_huruf(t[i - 1]);
    final kanan = i == t.length - 1 || !_huruf(t[i + 1]);
    return kiri && kanan;
  }

  static int _lompatiKata(String t, int i) {
    var j = i;
    while (j < t.length && !_angka(t[j]) && t[j].trim().isNotEmpty) {
      const berhenti = {'+', '-', '*', '/', '(', ')', '%'};
      if (berhenti.contains(t[j])) break;
      j++;
    }
    return j == i ? i + 1 : j;
  }
}

enum _Jenis { angka, tanda }

class _Token {
  final _Jenis jenis;
  final num nilai;
  final String teks;

  const _Token.angka(this.nilai)
      : jenis = _Jenis.angka,
        teks = '';
  const _Token.tanda(this.teks)
      : jenis = _Jenis.tanda,
        nilai = 0;
}

/// Pembaca turun-rekursif: jumlah -> kali -> satuan.
///
/// Ditulis tangan, bukan memakai paket penilai ekspresi, karena yang dibutuhkan
/// cuma empat operasi dan tanda kurung — sedangkan paket penilai umum menerima
/// jauh lebih banyak daripada yang pernah diketik orang di dalam catatan
/// harian, dan setiap yang diterima adalah sesuatu yang harus dimengerti saat
/// hasilnya aneh.
class _Pembaca {
  final List<_Token> t;
  int i = 0;
  _Pembaca(this.t);

  bool get habis => i >= t.length;
  _Token? get kini => i < t.length ? t[i] : null;

  bool _tanda(String s) {
    final k = kini;
    if (k != null && k.jenis == _Jenis.tanda && k.teks == s) {
      i++;
      return true;
    }
    return false;
  }

  double ekspresi() {
    var v = _kali();
    while (true) {
      if (_tanda('+')) {
        v += _kali();
      } else if (_tanda('-')) {
        v -= _kali();
      } else {
        return v;
      }
    }
  }

  double _kali() {
    var v = _satuan();
    while (true) {
      if (_tanda('*')) {
        v *= _satuan();
      } else if (_tanda('/')) {
        final b = _satuan();
        // Bagi nol menghasilkan tak-hingga, dan tak-hingga yang tampil di pita
        // hitungan lebih membingungkan daripada tak ada hasil sama sekali.
        if (b == 0) throw StateError('bagi nol');
        v /= b;
      } else if (_tanda('%')) {
        // "50000 % 10" dibaca sebagai sepuluh persen dari 50000 — itu yang
        // dimaksud orang saat menulis persen di dalam catatan belanja, bukan
        // sisa bagi.
        v = v * _satuan() / 100;
      } else {
        return v;
      }
    }
  }

  double _satuan() {
    if (_tanda('-')) return -_satuan();
    if (_tanda('+')) return _satuan();
    if (_tanda('(')) {
      final v = ekspresi();
      _tanda(')');
      return v;
    }
    final k = kini;
    if (k == null || k.jenis != _Jenis.angka) throw StateError('bukan angka');
    i++;
    return k.nilai.toDouble();
  }
}
