/// Parser nominal uang yang menerima cara tulis sehari-hari.
///
/// User diminta bisa menulis "10K + 23.500 + 1 juta" tanpa memikirkan format.
/// Di sinilah kelonggaran itu diterjemahkan jadi angka.
///
/// ATURAN PEMISAH — ini bagian yang paling gampang salah:
///   Dengan satuan  : koma/titik = DESIMAL   -> "1,3 juta" = 1.300.000
///   Tanpa satuan   : koma/titik = RIBUAN    -> "23.500"   = 23.500
/// Alasannya, orang menulis "23.500" untuk dua puluh tiga ribu lima ratus, tapi
/// menulis "1,3 juta" untuk satu koma tiga juta. Dua konvensi ini hidup
/// berdampingan di kalimat yang sama, jadi satuannya yang jadi penentu.
library;

class Money {
  /// Nominal terbesar yang diterima: 999.999.999.999.999 (≈999 triliun).
  ///
  /// Ada batasnya karena dua hal yang keduanya menghasilkan angka SALAH tanpa
  /// pernah terlihat salah:
  ///
  /// 1. **Presisi.** Nominal dibaca lewat `double` (perlu, karena "1,3 juta"
  ///    ada koma). `double` hanya eksak sampai 2^53 ≈ 9×10^15 — di atas itu
  ///    "9999999999999999" diam-diam jadi 10000000000000000. Batas ini duduk
  ///    tepat di bawah ambang tersebut.
  ///
  /// 2. **Melingkar.** Tanpa batas, angka raksasa MENEMPEL di nilai int64
  ///    terbesar saat dibulatkan, dan menambah 1 sesudahnya membuatnya
  ///    melingkar jadi NEGATIF. Itu bug yang benar-benar dilaporkan: masukkan
  ///    angka belasan digit, tambah satu lagi, saldonya jadi minus.
  ///
  /// Angka sebesar ini tak akan pernah muncul di catatan harian pribadi, jadi
  /// menolaknya tak merugikan siapa pun — sedangkan menerimanya diam-diam
  /// merusak seluruh saldo berjalan.
  static const maks = 999999999999999;

  /// Satuan dan pengalinya. Urutan penting: yang lebih panjang dulu, supaya
  /// "juta" tidak keburu cocok dengan "jt" atau "j".
  static const _units = <String, int>{
    'miliar': 1000000000,
    'milyar': 1000000000,
    'juta': 1000000,
    'jt': 1000000,
    'ribu': 1000,
    'rb': 1000,
    'k': 1000,
    'm': 1000000, // 'm' = juta dalam percakapan sehari-hari, bukan mili
  };

  /// Ubah satu potong teks jadi angka. Kembalikan null kalau tak terbaca.
  static int? parseOne(String raw) => _urai(raw).nilai;

  /// Isi [parseOne], dengan satu keterangan tambahan: [kebesaran] true bila
  /// potongannya terbaca sebagai angka tetapi di atas [maks]. Dipakai
  /// [jumlahKetat] supaya angka kelewat besar dilaporkan sebagai "di atas
  /// batas", bukan "tidak terbaca".
  static ({int? nilai, bool kebesaran}) _urai(String raw) {
    var s = raw.trim().toLowerCase();
    if (s.isEmpty) return (nilai: null, kebesaran: false);

    // Buang simbol mata uang & spasi pemisah.
    s = s.replaceAll(RegExp(r'(rp\.?|idr)', caseSensitive: false), '').trim();
    if (s.isEmpty) return (nilai: null, kebesaran: false);

    final negatif = s.startsWith('-');
    if (negatif) s = s.substring(1).trim();

    // Cari satuan di ekor.
    int pengali = 1;
    for (final e in _units.entries) {
      final re = RegExp('${e.key}\$');
      if (re.hasMatch(s)) {
        pengali = e.value;
        s = s.replaceFirst(re, '').trim();
        break;
      }
    }

    if (s.isEmpty) return (nilai: null, kebesaran: false);

    int hasil;
    if (pengali > 1) {
      // Ada satuan -> koma/titik adalah desimal. "1,3" dan "1.3" sama-sama 1.3.
      final angka = double.tryParse(s.replaceAll(',', '.'));
      if (angka == null || !angka.isFinite) {
        return (nilai: null, kebesaran: false);
      }
      // Dibatasi SEBELUM dibulatkan. Membulatkan lebih dulu berarti angka yang
      // kelewat besar sudah terlanjur menempel di batas int64, dan sesudah itu
      // tak ada cara membedakannya dari angka yang memang sebesar itu.
      if (angka * pengali > maks) return (nilai: null, kebesaran: true);
      hasil = (angka * pengali).round();
    } else {
      // Tanpa satuan -> koma/titik adalah pemisah ribuan, dibuang.
      final bersih = s.replaceAll(RegExp(r'[.,\s]'), '');
      // int dulu, BUKAN double: bilangan bulat panjang dibaca persis apa adanya
      // lewat int.tryParse, sedangkan lewat double ia dibulatkan diam-diam
      // begitu melewati 16 digit.
      final bulat = int.tryParse(bersih);
      if (bulat != null) {
        if (bulat > maks) return (nilai: null, kebesaran: true);
        hasil = bulat;
      } else {
        final angka = double.tryParse(bersih);
        if (angka == null || !angka.isFinite) {
          return (nilai: null, kebesaran: false);
        }
        if (angka > maks) return (nilai: null, kebesaran: true);
        hasil = angka.round();
      }
    }

    return (nilai: negatif ? -hasil : hasil, kebesaran: false);
  }

  /// Jumlah semua potongan nominal di [raw], KETAT: satu potongan yang tak
  /// terbaca menggagalkan seluruhnya. Beda dari [parseList], yang membuang
  /// potongan itu diam-diam dan menjumlah sisanya (cocok untuk catatan
  /// berhitung, berbahaya untuk uang yang benar-benar dicatat).
  ///
  /// Pemisahnya sama dengan [parseList]. Hasilnya SELALU salah satu dari
  /// jumlah (lebih dari nol dan paling besar [maks]) atau satu kalimat galat
  /// yang bisa langsung ditampilkan. Jumlah di atas [maks] DITOLAK, tidak
  /// pernah dijepit, dan dicek di tiap potongan supaya tak ada luapan.
  static ({int? nilai, String? galat}) jumlahKetat(String raw) {
    final potongan = raw
        .split(RegExp(r'[+\n;]|,\s'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (potongan.isEmpty) {
      return (nilai: null, galat: 'Nominal belum diisi.');
    }
    final batas = 'Nominal di atas batas ${penuh(maks)}.';
    var jumlah = 0;
    for (final p in potongan) {
      final r = _urai(p);
      if (r.kebesaran) return (nilai: null, galat: batas);
      final n = r.nilai;
      if (n == null) {
        return (nilai: null, galat: 'Nominal tidak terbaca: "$p".');
      }
      if (n < 0) return (nilai: null, galat: 'Nominal tidak boleh negatif.');
      if (n > maks - jumlah) return (nilai: null, galat: batas);
      jumlah += n;
    }
    if (jumlah == 0) {
      return (nilai: null, galat: 'Nominal harus lebih dari nol.');
    }
    return (nilai: jumlah, galat: null);
  }

  /// Ubah satu baris berisi beberapa nominal jadi daftar angka.
  /// Pemisah yang diterima: `+`, koma-dengan-spasi, baris baru.
  ///
  /// Contoh: "10K + 23.500 + 1 juta" -> [10000, 23500, 1000000]
  static List<int> parseList(String raw) {
    if (raw.trim().isEmpty) return const [];
    // Koma dipakai dua arti (desimal & pemisah). Yang dianggap pemisah hanya
    // koma yang diikuti spasi — "1,3 juta" tetap utuh, "10rb, 20rb" terpecah.
    final potongan = raw
        .split(RegExp(r'[+\n;]|,\s'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    final out = <int>[];
    for (final p in potongan) {
      final n = parseOne(p);
      if (n != null) out.add(n);
    }
    return out;
  }

  /// Format angka jadi teks rupiah ringkas untuk ditampilkan.
  /// 1.300.000 -> "1,3jt" · 23.500 -> "23,5rb" · 500 -> "500"
  static String ringkas(int n) {
    final neg = n < 0;
    final a = n.abs();
    String s;
    if (a >= 1000000) {
      s = '${_desimal(a / 1000000)}jt';
    } else if (a >= 1000) {
      s = '${_desimal(a / 1000)}rb';
    } else {
      s = a.toString();
    }
    return neg ? '-$s' : s;
  }

  /// Format penuh dengan pemisah ribuan: 1300000 -> "1.300.000"
  static String penuh(int n) {
    final neg = n < 0;
    final s = n.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return neg ? '-${b.toString()}' : b.toString();
  }

  static String _desimal(double v) {
    // Satu angka di belakang koma, dan ".0" dibuang supaya "2jt" bukan "2,0jt".
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s.replaceAll('.', ',');
  }

  /// Golongan nominal untuk statistik (§12 dokumen arsitektur).
  static String kategori(int n) {
    final a = n.abs();
    if (a < 20000) return '<20K';
    if (a <= 50000) return '20-50K';
    if (a <= 100000) return '50-100K';
    return '>100K';
  }

  static const kategoriUrut = ['<20K', '20-50K', '50-100K', '>100K'];
}
