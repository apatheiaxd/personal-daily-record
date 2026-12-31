import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';


/// SISTEM DESAIN — "meja kerja premium", bukan dashboard.
///
/// Tiga hukum yang mengikat seluruh aplikasi:
///
/// 1. HIERARKI DIBANGUN TIPOGRAFI, BUKAN WARNA. Ukuran, bobot, dan jarak yang
///    memandu mata. Warna disimpan untuk makna (hijau selesai, merah keluar) —
///    kalau warna dipakai menghias, ia berhenti berarti.
///
/// 2. KARTU TIDAK BOLEH SERAGAM. Checklist harus terasa ringan, jurnal harus
///    terasa lapang untuk menulis, keuangan harus terasa tertata. Semuanya satu
///    keluarga, tapi tak ada yang kembar. Halaman yang semua kartunya sama
///    tinggi dan sama padat berubah jadi spreadsheet.
///
/// 3. RUANG KOSONG ADALAH KOMPONEN, bukan sisa yang harus diisi.
///
/// Kaca hanya untuk yang lewat sebentar (header, sidebar, dialog) — tak pernah
/// untuk tempat membaca. Aplikasi ini menampung jurnal panjang; keterbacaan
/// mengalahkan efek, selalu.
enum ModeTema { terang, gelap }

enum GayaBorder { halus, tegas, tanpa }

class Palette {
  final Color bg, bg2, paper, paperAlt, teks, redup, samar, garis;
  final Color hijau, merah, biru, oranye, ungu;
  final Brightness cerah;

  const Palette({
    required this.bg,
    required this.bg2,
    required this.paper,
    required this.paperAlt,
    required this.teks,
    required this.redup,
    required this.samar,
    required this.garis,
    required this.hijau,
    required this.merah,
    required this.biru,
    required this.oranye,
    required this.ungu,
    required this.cerah,
  });

  /// Siang: kertas hangat di atas meja kayu pucat. Bukan putih klinis — putih
  /// murni memantul terlalu keras untuk dibaca berjam-jam.
  static const terang = Palette(
    bg: Color(0xFFF3EEE6),
    bg2: Color(0xFFFAF6F0),
    paper: Color(0xFFFFFDFA),
    paperAlt: Color(0xFFF7F2EA),
    teks: Color(0xFF1A1815),
    redup: Color(0xFF7D766B),
    samar: Color(0xFFA9A296),
    garis: Color(0x12000000),
    hijau: Color(0xFF3F8F5F),
    merah: Color(0xFFB44B3A),
    biru: Color(0xFF35648F),
    oranye: Color(0xFFCE7328),
    ungu: Color(0xFF6A4E96),
    cerah: Brightness.light,
  );

  /// Malam: meja yang sama, lampu diredupkan. Abu hangat, bukan hitam pekat —
  /// kontras ekstrem justru melelahkan mata di ruang gelap.
  static const gelap = Palette(
    bg: Color(0xFF121110),
    bg2: Color(0xFF1A1917),
    paper: Color(0xFF212019),
    paperAlt: Color(0xFF272520),
    teks: Color(0xFFF2EDE3),
    redup: Color(0xFF9A9287),
    samar: Color(0xFF6E675E),
    garis: Color(0x1AFFFFFF),
    hijau: Color(0xFF74C48D),
    merah: Color(0xFFE0836C),
    biru: Color(0xFF7BA8DC),
    oranye: Color(0xFFEDA063),
    ungu: Color(0xFFAC8FDF),
    cerah: Brightness.dark,
  );
}

/// Bentuk sudut permukaan — dipisah dari gaya supaya bisa dicampur bebas.
///
/// Gaya menentukan *watak* (bayangan, isian, palet); sudut menentukan
/// *siluetnya*. Memisah keduanya melipatgandakan kemungkinan tanpa
/// melipatgandakan kode: brutalism bersudut pil, glass bersudut siku, dan
/// keduanya tetap masuk akal.
enum Sudut { ikutGaya, siku, lembut, membulat, pil, miring, asimetris }

extension SudutX on Sudut {
  String get label => switch (this) {
        Sudut.ikutGaya => 'Ikut gaya',
        Sudut.siku => 'Siku',
        Sudut.lembut => 'Lembut',
        Sudut.membulat => 'Membulat',
        Sudut.pil => 'Pil',
        Sudut.miring => 'Miring',
        Sudut.asimetris => 'Asimetris',
      };
}

/// Seberapa rapat isi di dalam permukaan. Ruang kosong adalah komponen, dan
/// ini pengaturnya.
enum Kepadatan { rapat, normal, lega, sangatLega }

extension KepadatanX on Kepadatan {
  String get label => switch (this) {
        Kepadatan.rapat => 'Rapat',
        Kepadatan.normal => 'Normal',
        Kepadatan.lega => 'Lega',
        Kepadatan.sangatLega => 'Sangat lega',
      };
  double get tambahan => switch (this) {
        Kepadatan.rapat => -5,
        Kepadatan.normal => 0,
        Kepadatan.lega => 6,
        Kepadatan.sangatLega => 13,
      };
}

enum Aksen { oranye, biru, hijau, ungu, merah }

extension AksenX on Aksen {
  String get label => switch (this) {
        Aksen.oranye => 'Oranye',
        Aksen.biru => 'Biru',
        Aksen.hijau => 'Hijau',
        Aksen.ungu => 'Ungu',
        Aksen.merah => 'Merah',
      };
  Color get warna => switch (this) {
        Aksen.oranye => C.oranye,
        Aksen.biru => C.biru,
        Aksen.hijau => C.hijau,
        Aksen.ungu => C.ungu,
        Aksen.merah => C.merah,
      };
}

// ── GAYA VISUAL ──────────────────────────────────────────────────────────────
//
// Aliran desain yang bisa dipilih. Ini BUKAN sekadar ganti warna: tiap aliran
// punya keyakinan sendiri soal apa itu "permukaan".
//
//   Brutalism  percaya permukaan itu benda keras — sudut siku, garis tebal,
//              bayangan padat yang tak mengabur karena benda nyata tak punya
//              bayangan lembut di bawah lampu keras.
//   Glass      percaya permukaan itu lapisan tembus yang membiarkan latarnya
//              terlihat samar — maka ia butuh sesuatu di belakang untuk
//              dilihat, dan kehilangan seluruh maknanya di atas warna polos.
//   Clay       percaya permukaan itu benda lunak yang ditekan — gembung,
//              bayangan ganda (gelap di bawah, terang di atas).
//   Neumorph   percaya permukaan itu SAMA dengan latarnya, cuma terangkat atau
//              tertekan — maka tak boleh ada beda warna sama sekali.
//
// Karena keyakinan itu berbeda-beda, yang diatur di sini bukan cuma radius:
// tapi juga apakah ada border, bagaimana bayangannya jatuh, apakah isiannya
// bergradasi, dan kadang seluruh paletnya.
enum Gaya {
  editorial,
  minimalism,
  swiss,
  glass,
  liquidGlass,
  brutalism,
  neoBrutalism,
  cyber,
  candy,
  claymorphism,
  neumorphism,
  skeuomorphism,
  retro,
}

class SpekGaya {
  final String label;
  final String deskripsi;

  final double radius;
  final double lebarBorder;

  /// 0 = tanpa border, 1 = garis samar, 2 = garis tegas warna teks.
  final int tegasBorder;

  /// Bayangan padat tanpa blur, digeser — ciri brutalism.
  final bool bayangKeras;

  /// Dua bayangan berlawanan (gelap + terang) — clay & neumorphism.
  final bool bayangGanda;

  /// Permukaan semi-tembus + buram latar — keluarga glass.
  final bool tembus;

  /// Isian bergradasi, bukan warna rata.
  final bool gradien;

  /// Sorotan tipis di tepi atas — kesan bidang memantulkan cahaya.
  final bool sorotAtas;

  /// Cahaya berwarna aksen di sekeliling — cyber.
  final bool berpendar;

  final double kuatBayang;
  final double bobotTambahan;
  final double padatTambahan;

  /// Palet khusus gaya. null = pakai palet bawaan (terang/gelap).
  final Palette? paletTerang;
  final Palette? paletGelap;

  /// Gaya yang hanya masuk akal gelap (cyber) atau hanya terang (candy).
  final ModeTema? paksaMode;

  const SpekGaya({
    required this.label,
    required this.deskripsi,
    this.radius = 16,
    this.lebarBorder = 1,
    this.tegasBorder = 1,
    this.bayangKeras = false,
    this.bayangGanda = false,
    this.tembus = false,
    this.gradien = false,
    this.sorotAtas = false,
    this.berpendar = false,
    this.kuatBayang = 1,
    this.bobotTambahan = 0,
    this.padatTambahan = 0,
    this.paletTerang,
    this.paletGelap,
    this.paksaMode,
  });
}

extension GayaX on Gaya {
  SpekGaya get spek => switch (this) {
        Gaya.editorial => const SpekGaya(
            label: 'Editorial',
            deskripsi: 'Kertas hangat, bayangan tipis, tipografi memimpin',
          ),
        Gaya.minimalism => const SpekGaya(
            label: 'Minimalism',
            deskripsi: 'Tanpa bayangan, tanpa garis. Hanya jarak dan huruf',
            radius: 4,
            tegasBorder: 0,
            kuatBayang: 0,
            padatTambahan: 8,
            bobotTambahan: -100,
          ),
        Gaya.swiss => SpekGaya(
            label: 'Swiss',
            deskripsi: 'Kisi ketat, merah-hitam, sudut siku, huruf tebal',
            radius: 0,
            lebarBorder: 1.4,
            tegasBorder: 2,
            kuatBayang: 0,
            bobotTambahan: 100,
            padatTambahan: -2,
            paletTerang: _swiss,
          ),
        Gaya.glass => const SpekGaya(
            label: 'Glassmorphism',
            deskripsi: 'Lapisan tembus dan buram, paling hidup di atas gambar',
            radius: 22,
            tembus: true,
            tegasBorder: 2,
            lebarBorder: 1.4,
            kuatBayang: 0.5,
            sorotAtas: true,
            padatTambahan: 2,
          ),
        Gaya.liquidGlass => const SpekGaya(
            label: 'Liquid Glass',
            deskripsi: 'Kaca cair: sudut sangat bulat, tepi memantul',
            radius: 34,
            tembus: true,
            tegasBorder: 2,
            lebarBorder: 1.8,
            kuatBayang: 0.4,
            sorotAtas: true,
            gradien: true,
            padatTambahan: 5,
          ),
        Gaya.brutalism => const SpekGaya(
            label: 'Brutalism',
            deskripsi: 'Sudut siku, garis setebal 3px, bayangan padat menggeser',
            radius: 0,
            lebarBorder: 3,
            tegasBorder: 2,
            bayangKeras: true,
            bobotTambahan: 200,
            padatTambahan: 1,
          ),
        Gaya.neoBrutalism => SpekGaya(
            label: 'Neo-Brutalism',
            deskripsi: 'Brutalism yang berwarna terang dan riang',
            radius: 6,
            lebarBorder: 3,
            tegasBorder: 2,
            bayangKeras: true,
            bobotTambahan: 200,
            padatTambahan: 2,
            paletTerang: _neoBrut,
            paksaMode: ModeTema.terang,
          ),
        Gaya.cyber => SpekGaya(
            label: 'Cyber',
            deskripsi: 'Gelap pekat, tepi neon, huruf lebar-tetap, berpendar',
            radius: 2,
            lebarBorder: 1.5,
            tegasBorder: 2,
            berpendar: true,
            kuatBayang: 1.6,
            paksaMode: ModeTema.gelap,
            paletGelap: _cyber,
          ),
        Gaya.candy => SpekGaya(
            label: 'Candy',
            deskripsi: 'Pastel manis, sudut gembung, bayangan ikut berwarna',
            radius: 30,
            tegasBorder: 0,
            gradien: true,
            kuatBayang: 2.2,
            padatTambahan: 4,
            paletTerang: _candy,
            paksaMode: ModeTema.terang,
          ),
        Gaya.claymorphism => SpekGaya(
            label: 'Claymorphism',
            deskripsi: 'Benda lunak yang ditekan: gembung, bayangan ganda',
            radius: 34,
            tegasBorder: 0,
            bayangGanda: true,
            gradien: true,
            kuatBayang: 1.5,
            padatTambahan: 8,
            paletTerang: _clay,
          ),
        Gaya.neumorphism => SpekGaya(
            label: 'Neumorphism',
            deskripsi: 'Permukaan sewarna latar, terangkat oleh cahaya saja',
            radius: 20,
            tegasBorder: 0,
            bayangGanda: true,
            kuatBayang: 1.3,
            padatTambahan: 4,
            paletTerang: _neu,
            paksaMode: ModeTema.terang,
          ),
        Gaya.skeuomorphism => const SpekGaya(
            label: 'Skeuomorphism',
            deskripsi: 'Meniru benda nyata: bidang bergradasi, tepi memantul',
            radius: 10,
            lebarBorder: 1.2,
            tegasBorder: 2,
            gradien: true,
            sorotAtas: true,
            kuatBayang: 1.8,
            padatTambahan: 2,
          ),
        Gaya.retro => SpekGaya(
            label: 'Retro',
            deskripsi: 'Oranye-cokelat 70-an, sudut bulat lebar, hangat',
            radius: 26,
            lebarBorder: 2,
            tegasBorder: 2,
            gradien: true,
            kuatBayang: 0.9,
            bobotTambahan: 100,
            padatTambahan: 3,
            paletTerang: _retro,
            paksaMode: ModeTema.terang,
          ),
      };

  String get label => spek.label;
}

/// Palet khusus beberapa gaya. Ditulis penuh, bukan hasil menggeser palet
/// bawaan: aliran seperti cyber dan candy bukan "editorial dengan warna lain",
/// hubungan antar-warnanya memang berbeda.
const _cyber = Palette(
  bg: Color(0xFF05070C), bg2: Color(0xFF090D16), paper: Color(0xFF0C1220),
  paperAlt: Color(0xFF111A2C), teks: Color(0xFFD6F2FF), redup: Color(0xFF7793AE),
  samar: Color(0xFF4A6580), garis: Color(0x2622E7F5),
  hijau: Color(0xFF3BF5A0), merah: Color(0xFFFF4D6D), biru: Color(0xFF4DA6FF),
  oranye: Color(0xFF22E7F5), ungu: Color(0xFFB47CFF), cerah: Brightness.dark,
);

const _candy = Palette(
  bg: Color(0xFFFFF0F6), bg2: Color(0xFFFFF6FA), paper: Color(0xFFFFFFFF),
  paperAlt: Color(0xFFFFE9F2), teks: Color(0xFF4A2C40), redup: Color(0xFF9C7089),
  samar: Color(0xFFCEA4BB), garis: Color(0x14A0508A),
  hijau: Color(0xFF3FC9A3), merah: Color(0xFFFF6B8A), biru: Color(0xFF5FA8E8),
  oranye: Color(0xFFFF9A5B), ungu: Color(0xFFB77BE8), cerah: Brightness.light,
);

const _clay = Palette(
  bg: Color(0xFFEDE9F6), bg2: Color(0xFFF3F0FA), paper: Color(0xFFF7F5FD),
  paperAlt: Color(0xFFEBE6F7), teks: Color(0xFF35304A), redup: Color(0xFF7A7396),
  samar: Color(0xFFA9A2C2), garis: Color(0x14403A66),
  hijau: Color(0xFF52B98C), merah: Color(0xFFE4707F), biru: Color(0xFF6C8BE0),
  oranye: Color(0xFFE8945A), ungu: Color(0xFF8E77D8), cerah: Brightness.light,
);

const _swiss = Palette(
  bg: Color(0xFFF2F2F0), bg2: Color(0xFFFAFAF8), paper: Color(0xFFFFFFFF),
  paperAlt: Color(0xFFEDEDEA), teks: Color(0xFF0A0A0A), redup: Color(0xFF5C5C5C),
  samar: Color(0xFF8E8E8E), garis: Color(0x1F000000),
  hijau: Color(0xFF00794F), merah: Color(0xFFE00000), biru: Color(0xFF0047AB),
  oranye: Color(0xFFE00000), ungu: Color(0xFF4B2E83), cerah: Brightness.light,
);

const _neoBrut = Palette(
  bg: Color(0xFFFFF6E0), bg2: Color(0xFFFFFBEF), paper: Color(0xFFFFFFFF),
  paperAlt: Color(0xFFFFE9A8), teks: Color(0xFF10100E), redup: Color(0xFF4A4740),
  samar: Color(0xFF7C776C), garis: Color(0x33000000),
  hijau: Color(0xFF00C27A), merah: Color(0xFFFF4B3E), biru: Color(0xFF2F6BFF),
  oranye: Color(0xFFFFB300), ungu: Color(0xFF9B5DE5), cerah: Brightness.light,
);

const _retro = Palette(
  bg: Color(0xFFF3E3C3), bg2: Color(0xFFF8EDD6), paper: Color(0xFFFDF4E3),
  paperAlt: Color(0xFFEFDCBB), teks: Color(0xFF3A2416), redup: Color(0xFF7C5B3E),
  samar: Color(0xFFA98A66), garis: Color(0x24603A1E),
  hijau: Color(0xFF6E8B3D), merah: Color(0xFFC1440E), biru: Color(0xFF3F6E8C),
  oranye: Color(0xFFD9761F), ungu: Color(0xFF8A5A78), cerah: Brightness.light,
);

const _neu = Palette(
  bg: Color(0xFFE4E7EC), bg2: Color(0xFFE4E7EC), paper: Color(0xFFE4E7EC),
  paperAlt: Color(0xFFE0E3E9), teks: Color(0xFF3C4350), redup: Color(0xFF7E8797),
  samar: Color(0xFFA8B0BE), garis: Color(0x0F2A3040),
  hijau: Color(0xFF4E9E76), merah: Color(0xFFC2635A), biru: Color(0xFF5379A8),
  oranye: Color(0xFFC98547), ungu: Color(0xFF7A66A8), cerah: Brightness.light,
);

class C {
  static Palette _p = Palette.terang;
  static Aksen _aksen = Aksen.oranye;
  static GayaBorder _border = GayaBorder.halus;
  static Gaya _gaya = Gaya.editorial;
  static ModeTema _modeDiminta = ModeTema.terang;
  static Sudut _sudut = Sudut.ikutGaya;
  static Kepadatan _kepadatan = Kepadatan.normal;
  static double _skalaHuruf = 1.0;
  static double _kuatBayang = 1.0;

  // ── warna pilihan sendiri ───────────────────────────────────────────────
  //
  // Ketiganya BOLEH null, dan null di sini bukan "belum diisi" melainkan
  // pilihan yang sah: **ikut gaya**. Disimpan terpisah dari [Palette] supaya
  // berganti gaya tak menghapus warna pilihan, dan melepas warna pilihan
  // mengembalikan gaya persis seperti semula — bukan ke warna bawaan yang
  // kebetulan mirip.
  static Color? _warnaLatar;
  static Color? _warnaKartu;
  static Color? _warnaTepi;

  static void pakai({
    ModeTema? mode,
    Aksen? aksen,
    GayaBorder? border,
    Gaya? gaya,
    Sudut? sudut,
    Kepadatan? kepadatan,
    double? skalaHuruf,
    double? kuatBayang,
    // Dibungkus record, bukan `Color?` telanjang. Di parameter opsional, null
    // berarti "tidak diubah" — sedangkan null sebagai NILAI berarti "ikut
    // gaya". Dua arti itu tak bisa dibedakan tanpa pembungkus, dan tanpa ini
    // MELEPAS warna pilihan mustahil dilakukan.
    ({Color? nilai})? warnaLatar,
    ({Color? nilai})? warnaKartu,
    ({Color? nilai})? warnaTepi,
  }) {
    if (warnaLatar != null) _warnaLatar = warnaLatar.nilai;
    if (warnaKartu != null) _warnaKartu = warnaKartu.nilai;
    if (warnaTepi != null) _warnaTepi = warnaTepi.nilai;
    if (mode != null) _modeDiminta = mode;
    if (aksen != null) _aksen = aksen;
    if (border != null) _border = border;
    if (gaya != null) _gaya = gaya;
    if (sudut != null) _sudut = sudut;
    if (kepadatan != null) _kepadatan = kepadatan;
    if (skalaHuruf != null) _skalaHuruf = skalaHuruf.clamp(0.8, 1.45);
    if (kuatBayang != null) _kuatBayang = kuatBayang.clamp(0, 2.5);
    _hitungPalet();
  }

  static Sudut get sudut => _sudut;
  static Kepadatan get kepadatan => _kepadatan;
  static double get skalaHuruf => _skalaHuruf;
  static double get kuatBayangUser => _kuatBayang;

  /// Palet akhir = mode yang diminta, KECUALI gaya memaksa sebaliknya, lalu
  /// ditimpa palet khusus gaya kalau ada.
  ///
  /// Cyber dipaksa gelap dan candy dipaksa terang bukan karena selera: cyber
  /// terang kehilangan pendarnya (neon di atas putih cuma jadi warna cerah),
  /// dan candy gelap kehilangan sifat pastelnya.
  static void _hitungPalet() {
    final s = _gaya.spek;
    final m = s.paksaMode ?? _modeDiminta;
    if (m == ModeTema.gelap) {
      _p = s.paletGelap ?? Palette.gelap;
    } else {
      _p = s.paletTerang ?? Palette.terang;
    }
  }

  static ModeTema get mode => _p.cerah == Brightness.dark ? ModeTema.gelap : ModeTema.terang;
  static ModeTema get modeDiminta => _modeDiminta;
  static Aksen get aksen => _aksen;
  static Gaya get gaya => _gaya;
  static SpekGaya get spek => _gaya.spek;

  static Color get bg => _warnaLatar ?? _p.bg;

  /// Pasangan gelap/terang untuk gradien latar.
  ///
  /// Diturunkan dari warna pilihan, bukan dipilih terpisah: meminta user
  /// memilih DUA warna latar yang serasi adalah pekerjaan desainer, dan
  /// hasilnya hampir selalu lebih buruk daripada satu warna yang digeser
  /// sedikit.
  static Color get bg2 => _warnaLatar == null ? _p.bg2 : _geser(_warnaLatar!, 0.04);

  static Color get paper => _warnaKartu ?? _p.paper;

  /// Permukaan kedua — dipakai untuk bagian yang harus terbaca "sedikit lain"
  /// dari kartu utama (baris berselang, isian, kartu di dalam kartu).
  static Color get paperAlt =>
      _warnaKartu == null ? _p.paperAlt : _geser(_warnaKartu!, -0.03);

  /// Menggeser warna ke arah lebih terang (+) atau lebih gelap (−).
  ///
  /// Lewat HSL, bukan menimpa dengan hitam/putih beralpha: menimpa membuat
  /// warna jenuh kehilangan warnanya dan berakhir keabu-abuan.
  static Color _geser(Color w, double n) {
    final h = HSLColor.fromColor(w);
    return h.withLightness((h.lightness + n).clamp(0.0, 1.0)).toColor();
  }

  static Color get teks => _p.teks;
  static Color get redup => _p.redup;
  static Color get samar => _p.samar;
  static Color get hijau => _p.hijau;
  static Color get merah => _p.merah;
  static Color get biru => _p.biru;
  static Color get oranye => _p.oranye;
  static Color get ungu => _p.ungu;
  static Color get utama => _aksen.warna;
  static bool get gelapMode => _p.cerah == Brightness.dark;

  /// Warna garis tepi. Gaya menentukan SEBERAPA tegas, pilihan user
  /// menggesernya lebih halus atau lebih tegas dari situ — jadi "tanpa border"
  /// tetap dihormati walau gayanya brutalism.
  static Color get border {
    // "Tanpa border" tetap menang di atas warna pilihan: itu keputusan tentang
    // ADA atau TIDAKNYA garis, bukan tentang warnanya. Memberi warna pada
    // garis yang sengaja ditiadakan akan memunculkannya kembali tanpa diminta.
    if (_border == GayaBorder.tanpa) return const Color(0x00000000);
    if (_warnaTepi != null) return _warnaTepi!;
    final s = spek;
    if (s.tegasBorder == 0) {
      return _border == GayaBorder.tegas ? _p.teks.withValues(alpha: 0.14) : _p.garis;
    }
    if (s.tegasBorder == 2) {
      // Kaca memantulkan cahaya di tepinya; benda padat menunjukkan garis
      // gelap. Dua-duanya "tegas", tapi arah terangnya berlawanan.
      if (s.tembus) return Colors.white.withValues(alpha: gelapMode ? 0.22 : 0.55);
      if (s.berpendar) return utama.withValues(alpha: 0.55);
      return _p.teks.withValues(alpha: _border == GayaBorder.tegas ? 0.85 : 0.55);
    }
    return _border == GayaBorder.tegas ? _p.teks.withValues(alpha: 0.20) : _p.garis;
  }

  static double get lebarBorder {
    if (_border == GayaBorder.tanpa) return 0;
    final l = spek.lebarBorder;
    return _border == GayaBorder.tegas ? l * 1.3 : l;
  }

  static double get radius {
    final r = switch (_sudut) {
      Sudut.ikutGaya => spek.radius,
      Sudut.siku => 0,
      Sudut.lembut => 8,
      Sudut.membulat => 22,
      Sudut.pil => 999,
      Sudut.miring => spek.radius,
      Sudut.asimetris => spek.radius == 0 ? 18 : spek.radius,
    };
    return r.toDouble();
  }

  /// Siluet permukaan pada tinggi tertentu.
  ///
  /// Butuh tinggi karena "pil" berarti setengah tinggi, bukan angka tetap:
  /// radius 999 pada kartu pendek dan kartu tinggi menghasilkan bentuk yang
  /// sama sekali berbeda kalau tak dibatasi.
  static BorderRadius bentuk(double r, {double? tinggi}) {
    final batas = tinggi == null ? r : r.clamp(0, tinggi / 2);
    if (_sudut == Sudut.asimetris) {
      return BorderRadius.only(
        topLeft: Radius.circular(batas * 1.6),
        bottomRight: Radius.circular(batas * 1.6),
        topRight: const Radius.circular(4),
        bottomLeft: const Radius.circular(4),
      );
    }
    return BorderRadius.circular(batas.toDouble());
  }

  static bool get sudutMiring => _sudut == Sudut.miring;

  /// Tambahan kelegaan dalam kartu. Gaya gembung (clay, candy) butuh lebih
  /// banyak ruang dalam supaya bentuknya terbaca; brutalism justru mau padat.
  /// Pilihan kepadatan user ditumpuk di atasnya.
  static double get padatTambahan =>
      (spek.padatTambahan + _kepadatan.tambahan).clamp(-6, 22);
}

// ── TIPOGRAFI ────────────────────────────────────────────────────────────────
// Tangga editorial: lompatan besar di puncak (supaya judul benar-benar
// memimpin), lalu rapat di bawah (supaya isi tak berebut perhatian).
//   34 · 21 · 16 · 15,5 · 13 · 11,5 · 11
// Jarak baris MELEBAR seiring turunnya ukuran — teks kecil butuh lebih banyak
// udara, bukan lebih sedikit.

/// Penambah tebal huruf dari gaya. Brutalism menaikkan seluruh tangga satu
/// tingkat; gaya lain membiarkannya. Dipakai lewat [bobot] supaya tak ada satu
/// pun gaya huruf yang lupa ikut berubah.
FontWeight bobot(FontWeight dasar) {
  final tambah = C.spek.bobotTambahan;
  if (tambah == 0) return dasar;
  // Dihitung dari `value` (100..900), bukan dari `index` — indeks enum kebetulan
  // sejajar sekarang, tapi itu janji yang tak pernah dibuat siapa pun.
  final naik = (dasar.value + tambah).clamp(100, 900).toInt();
  return FontWeight.values.firstWhere((w) => w.value >= naik,
      orElse: () => FontWeight.w900);
}

/// Keluarga huruf khusus gaya. Cyber memakai huruf lebar-tetap karena itulah
/// yang membuatnya terbaca sebagai terminal, bukan sekadar tema gelap.
/// 'monospace' dipetakan Android ke huruf sistemnya, jadi tak menambah berkas.
String? get hurufGaya => C.gaya == Gaya.cyber ? 'monospace' : null;

/// Seluruh ukuran huruf lewat sini. Satu pengali global, bukan angka yang
/// diubah satu per satu — kalau ada satu gaya huruf yang lupa dilewatkan,
/// tangga tipografinya patah dan hierarkinya ikut hilang.
double uk(double dasar) => dasar * C.skalaHuruf;

/// Angka besar & judul utama. Satu per layar, tidak lebih.
TextStyle get kDisplay => TextStyle(
    fontSize: uk(34), fontWeight: bobot(FontWeight.w700), color: C.teks, height: 1.05,
    letterSpacing: -0.9, fontFamily: hurufGaya);

/// Judul halaman / tanggal.
TextStyle get kJudul => TextStyle(
    fontSize: uk(21), fontWeight: bobot(FontWeight.w700), color: C.teks, height: 1.15,
    letterSpacing: -0.4, fontFamily: hurufGaya);

/// Kepala bagian ala majalah: kecil, tebal, berjarak lebar.
TextStyle get kSeksi => TextStyle(
    fontSize: uk(11), fontWeight: bobot(FontWeight.w700), color: C.samar, letterSpacing: 1.5,
    fontFamily: hurufGaya);

TextStyle get kSub => TextStyle(
    fontSize: uk(16), fontWeight: bobot(FontWeight.w600), color: C.teks, fontFamily: hurufGaya);

TextStyle get kBlockNama => TextStyle(
    fontSize: uk(16), fontWeight: bobot(FontWeight.w600), color: C.teks, letterSpacing: -0.15,
    fontFamily: hurufGaya);

/// Teks yang dibaca lama — jurnal, catatan. Jarak baris 1,7 disengaja: ini
/// satu-satunya tempat di aplikasi yang benar-benar dibaca berparagraf.
TextStyle get kBaca =>
    TextStyle(fontSize: uk(15.5), color: C.teks, height: 1.7, fontFamily: hurufGaya);

TextStyle get kIsi =>
    TextStyle(fontSize: uk(15), color: C.teks, height: 1.5, fontFamily: hurufGaya);
TextStyle get kRedup =>
    TextStyle(fontSize: uk(13), color: C.redup, height: 1.55, fontFamily: hurufGaya);
TextStyle get kLabel => TextStyle(fontSize: uk(11.5), color: C.samar, fontWeight: FontWeight.w500);

/// Kutipan. Ini satu-satunya teks di aplikasi yang tugasnya BUKAN memberi
/// informasi, melainkan mengubah suasana hati sebentar — dan itu tak akan
/// terjadi pada 13px yang setara keterangan kecil.
///
/// Di layar yang isinya nyaris seluruhnya teks, satu-satunya cara membangun
/// tekanan adalah beda ukuran yang tegas. Kalau semua teks berukuran mirip,
/// mata membacanya sebagai satu bidang abu-abu dan tak ada yang menonjol.
/// Kutipan sengaja jadi yang terbesar sesudah judul, miring, dan berjarak baris
/// lega — supaya terbaca sebagai jeda, bukan sebagai baris data.
TextStyle get kKutip => TextStyle(
      fontSize: uk(19),
      height: 1.55,
      color: C.teks,
      fontStyle: FontStyle.italic,
      letterSpacing: -0.2,
    );

/// Sumber kutipan.
TextStyle get kSumber => TextStyle(
    fontSize: uk(12.5), color: C.samar, fontWeight: FontWeight.w600, letterSpacing: 0.3);

/// Judul entri FYI — nama tokoh atau istilahnya.
TextStyle get kFyiJudul => TextStyle(
    fontSize: uk(16.5), fontWeight: FontWeight.w700, color: C.teks, height: 1.3, letterSpacing: -0.2);

/// Uraian FYI. Lebih kecil dari kutipan, tapi jauh di atas keterangan — ini
/// masih dibaca, bukan dipindai.
TextStyle get kFyiIsi => TextStyle(fontSize: uk(14.5), height: 1.62, color: C.teks);

/// Angka yang dibandingkan (uang, persen). Tabular figures supaya kolomnya
/// lurus dan angka tak "bergoyang" saat berubah.
TextStyle angka(double ukuran, Color warna, [FontWeight w = FontWeight.w700]) => TextStyle(
      fontSize: uk(ukuran),
      fontWeight: w,
      color: warna,
      letterSpacing: -0.6,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

// ── GERAK ────────────────────────────────────────────────────────────────────

/// Satu kosakata gerak untuk SELURUH aplikasi.
///
/// Kekakuan itu hampir selalu dua hal, dan dua-duanya soal keseragaman.
///
/// Pertama, durasi yang dipilih ala kadarnya di tiap tempat — 180 di sini, 220
/// di sana, 260 di sebelahnya. Selisih sekecil itu tak pernah disadari satu per
/// satu, tapi hasilnya aplikasi yang terasa disusun dari potongan-potongan yang
/// tidak saling kenal.
///
/// Kedua, kurva yang berhenti mendadak. Benda nyata tak pernah berhenti
/// mendadak: ia melambat panjang, dan yang baru datang sedikit menyusul
/// melewati tujuannya sebelum menetap. Itulah yang membedakan "bergerak" dari
/// "berpindah tempat".
class Gerak {
  /// Sentuhan langsung: warna tombol, sakelar, penanda aktif. Harus terasa
  /// seketika — apa pun yang lebih lambat terbaca sebagai lag, bukan animasi.
  static const kilat = Duration(milliseconds: 150);

  /// Perubahan di tempat: kartu membesar, isi bertukar, pilihan berpindah.
  static const sedang = Duration(milliseconds: 280);

  /// Perpindahan besar: halaman, lembar bawah, layar penuh.
  static const halaman = Duration(milliseconds: 420);

  /// Kurva bawaan: berangkat cepat, melambat panjang di akhir.
  static const luwes = Curves.easeOutCubic;

  /// Untuk yang MASUK — menyusul sedikit di ujungnya, seperti benda bermassa.
  static const masuk = Curves.easeOutBack;

  /// Untuk yang berpindah tempat: berangkat dan tiba sama halusnya.
  static const pindah = Curves.easeInOutCubicEmphasized;
}

/// Perpindahan layar: bergeser SEDIKIT sambil memudar, bukan meluncur penuh.
///
/// Bawaan Android meluncurkan halaman baru dari tepi layar. Di aplikasi yang
/// isinya kartu-kartu di atas satu latar yang DIAM, luncuran penuh itu terbaca
/// seperti dua aplikasi yang saling menimpa — latarnya ikut tergeser padahal ia
/// sebenarnya sama. Geseran pendek plus pudar membuat layar baru terbaca sebagai
/// lapisan di atas yang sama.
class GeserPudar extends PageTransitionsBuilder {
  const GeserPudar();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final datang = CurvedAnimation(parent: animation, curve: Gerak.pindah);
    final pergi =
        CurvedAnimation(parent: secondaryAnimation, curve: Gerak.pindah);

    return SlideTransition(
      // Yang di BAWAH ikut bergeser sedikit ke kiri saat tertimpa. Tanpa ini
      // layar lama diam mematung di belakang, dan tumpukannya tak terbaca.
      position: Tween(begin: Offset.zero, end: const Offset(-0.05, 0))
          .animate(pergi),
      child: FadeTransition(
        opacity: datang,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.07, 0), end: Offset.zero)
              .animate(datang),
          child: child,
        ),
      ),
    );
  }
}

/// Gulir yang MEMANTUL di ujung.
///
/// Bawaan Android berhenti mendadak begitu daftar habis. Tak ada apa pun yang
/// memberi tahu bahwa itu memang ujungnya — jempol cuma merasa membentur
/// dinding, dan rasa "membentur" itulah yang paling sering disebut orang
/// sebagai aplikasi yang kaku. Pantulan menjawabnya tanpa satu kata pun.
class GulirLuwes extends MaterialScrollBehavior {
  const GulirLuwes();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

ThemeData buildTheme() => ThemeData(
      brightness: C.gelapMode ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: C.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: C.utama,
        brightness: C.gelapMode ? Brightness.dark : Brightness.light,
        surface: C.paper,
      ),
      useMaterial3: true,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: GeserPudar(),
        TargetPlatform.iOS: GeserPudar(),
      }),
      // Riak sentuh bawaan Material 3 melebar dari titik sentuh dengan lambat.
      // Di tombol sekecil ini ia baru selesai jauh sesudah jarinya diangkat,
      // dan yang terlihat justru riak yang tertinggal — bukan tanggapan.
      splashFactory: InkSparkle.splashFactory,
    );

// ── LATAR ────────────────────────────────────────────────────────────────────

/// Pola latar yang DIGAMBAR, bukan berkas gambar.
///
/// Semuanya dihasilkan kode: nol byte di APK, tajam di kerapatan layar mana
/// pun, dan ikut berubah warna saat tema atau gaya diganti — tiga hal yang tak
/// bisa dilakukan file JPG. Untuk foto sungguhan, ada album gambar milik user
/// sendiri (lihat [LatarCfg.album]).
enum PolaLatar { polos, gradien, titik, kisi, diagonal, topografi, grain, aurora }

extension PolaLatarX on PolaLatar {
  String get label => switch (this) {
        PolaLatar.polos => 'Polos',
        PolaLatar.gradien => 'Gradien',
        PolaLatar.titik => 'Titik',
        PolaLatar.kisi => 'Kisi',
        PolaLatar.diagonal => 'Garis miring',
        PolaLatar.topografi => 'Topografi',
        PolaLatar.grain => 'Grain',
        PolaLatar.aurora => 'Aurora',
      };
}

/// Pengaturan latar. Disimpan di Settings, dibaca [Latar].
class LatarCfg {
  static PolaLatar pola = PolaLatar.gradien;

  /// Path berkas gambar milik user. Kalau tak kosong, ia menang atas pola —
  /// gambar dan pola bersamaan cuma jadi ramai.
  static List<String> album = [];

  /// Jeda ganti gambar. 0 = diam di gambar pertama.
  static int detikGanti = 30;

  /// Tirai gelap di atas gambar. Ini bukan selera: tanpa tirai, teks gelap di
  /// atas foto terang (atau sebaliknya) jadi tak terbaca, dan foto yang dipilih
  /// user tak bisa diramalkan.
  static double redup = 0.35;

  static bool get pakaiGambar => album.isNotEmpty;
}

/// Latar halaman: pola atau album gambar, lalu isi halaman di atasnya.
class Latar extends StatefulWidget {
  final Widget child;

  /// Gambar latar memakai pola TERTENTU dan mengabaikan album — untuk petak
  /// pratinjau di halaman Personalitas. Alasannya sama dengan Paper.gayaPaksa:
  /// build() dijalankan belakangan, jadi menukar LatarCfg dari luar tak sampai.
  final PolaLatar? paksaPola;

  const Latar({super.key, required this.child, this.paksaPola});

  @override
  State<Latar> createState() => _LatarState();
}

class _LatarState extends State<Latar> {
  Timer? _t;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _mulai();
  }

  @override
  void didUpdateWidget(covariant Latar old) {
    super.didUpdateWidget(old);
    _mulai();
  }

  void _mulai() {
    _t?.cancel();
    if (LatarCfg.album.length < 2 || LatarCfg.detikGanti <= 0) return;
    _t = Timer.periodic(Duration(seconds: LatarCfg.detikGanti), (_) {
      if (!mounted) return;
      setState(() => _i = (_i + 1) % LatarCfg.album.length);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  /// Bentuk pohon yang dikembalikan SELALU SAMA: satu Stack berisi lima lapisan
  /// tetap, dengan [Latar.child] selalu di lapisan terakhir.
  ///
  /// Ini bukan soal kerapian, tapi perbaikan cacat yang nyata. Versi pertama
  /// mengembalikan `Container(child:)` untuk pola polos dan gradien, tapi
  /// `Stack([...,child])` untuk pola bergambar — jadi kedalaman `child`
  /// berpindah saat pola diganti menyeberangi kedua bentuk itu. Flutter tak bisa
  /// mencocokkan elemen yang berpindah tempat di pohon: ia membongkar seluruh
  /// cabang lalu membangunnya dari nol. Yang ikut terbongkar adalah PageView
  /// yang duduk DI DALAM Latar — State-nya hilang bersama posisi gulirnya, dan
  /// halaman melompat balik ke Workspace tiap kali user menyentuh sebagian pola
  /// di Personalitas. Gejalanya membingungkan justru karena hanya "sebagian":
  /// polos↔gradien aman, titik↔kisi aman, yang melompat cuma yang menyeberang.
  ///
  /// Karena itu lapisan yang sedang tak terpakai diisi [SizedBox.shrink], bukan
  /// dihilangkan dari daftar — panjang dan urutan children harus tetap.
  @override
  Widget build(BuildContext context) {
    final pola = widget.paksaPola ?? LatarCfg.pola;
    final pakaiGambar = widget.paksaPola == null && LatarCfg.pakaiGambar;
    final polos = !pakaiGambar && pola == PolaLatar.polos;
    final adaPola =
        !pakaiGambar && pola != PolaLatar.polos && pola != PolaLatar.gradien;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 0 — warna dasar: rata untuk polos, gradien untuk sisanya.
        Container(
          color: polos ? C.bg : null,
          decoration: polos
              ? null
              : BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [C.bg2, C.bg],
                    stops: const [0.0, 0.75],
                  ),
                ),
        ),

        // 1 — album gambar milik user.
        pakaiGambar
            ? AnimatedSwitcher(
                duration: const Duration(milliseconds: 900),
                child: Image.file(
                  File(LatarCfg.album[_i % LatarCfg.album.length]),
                  key: ValueKey(LatarCfg.album[_i % LatarCfg.album.length]),
                  fit: BoxFit.cover,
                  // Gambar yang hilang (dihapus dari luar aplikasi) tak boleh
                  // menampilkan kotak galat merah di seluruh layar — cukup jatuh
                  // kembali ke latar biasa.
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              )
            : const SizedBox.shrink(),

        // 2 — pola yang digambar kode.
        // RepaintBoundary: polanya statis, tak ada gunanya digambar ulang tiap
        // kali isi halaman berubah.
        adaPola
            ? RepaintBoundary(
                child: CustomPaint(
                  painter: _PolaPainter(pola, C.teks, C.utama, C.gelapMode),
                ),
              )
            : const SizedBox.shrink(),

        // 3 — tirai peredup, hanya berarti di atas gambar.
        pakaiGambar
            ? Container(
                color: (C.gelapMode ? Colors.black : C.bg)
                    .withValues(alpha: LatarCfg.redup.clamp(0, 0.92)),
              )
            : const SizedBox.shrink(),

        // 4 — isi halaman. SELALU lapisan terakhir; inilah yang dijaga.
        widget.child,
      ],
    );
  }
}

/// Latar untuk layar yang bisa muncul di DUA tempat.
///
/// Sebagian layar dipakai dua kali: sebagai salah satu halaman di dalam PageView
/// AppShell, dan sebagai layar penuh yang dibuka lewat Navigator dari sidebar.
/// Yang di dalam PageView TIDAK boleh menggambar latarnya sendiri.
///
/// Alasannya kelihatan begitu halaman diusap: latar milik halaman ikut bergeser
/// bersama halamannya, jadi pola atau foto di belakang teks ikut berjalan ke
/// samping — latar yang "menempel" pada halaman, bukan diam di belakang seluruh
/// aplikasi. Padahal AppShell sudah memasang satu Latar yang membungkus seluruh
/// PageView dan diam di tempat. Yang selama ini terlihat bergerak adalah
/// lapisan kedua yang tak perlu itu.
///
/// [sendiri] berarti "layar ini berdiri sendiri" — dibuka lewat Navigator.push
/// dan tak punya AppShell di belakangnya, jadi ia memang harus membawa latarnya.
class LatarLayar extends StatelessWidget {
  final bool sendiri;
  final Widget child;

  const LatarLayar({super.key, required this.sendiri, required this.child});

  @override
  Widget build(BuildContext context) => sendiri ? Latar(child: child) : child;
}

class _PolaPainter extends CustomPainter {
  final PolaLatar pola;
  final Color tinta;
  final Color aksen;
  final bool gelap;
  _PolaPainter(this.pola, this.tinta, this.aksen, this.gelap);

  @override
  void paint(Canvas c, Size s) {
    // Semua pola sangat pudar dengan sengaja. Latar yang terbaca sebagai
    // gambar akan bersaing dengan teks; latar yang benar cuma memberi
    // permukaan sesuatu untuk dipegang mata.
    final a = gelap ? 0.055 : 0.05;
    final p = Paint()
      ..color = tinta.withValues(alpha: a)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    switch (pola) {
      case PolaLatar.titik:
        final isi = Paint()..color = tinta.withValues(alpha: a * 1.6);
        const jarak = 26.0;
        for (var y = jarak / 2; y < s.height; y += jarak) {
          for (var x = jarak / 2; x < s.width; x += jarak) {
            c.drawCircle(Offset(x, y), 1.4, isi);
          }
        }

      case PolaLatar.kisi:
        const jarak = 34.0;
        for (var x = 0.0; x < s.width; x += jarak) {
          c.drawLine(Offset(x, 0), Offset(x, s.height), p);
        }
        for (var y = 0.0; y < s.height; y += jarak) {
          c.drawLine(Offset(0, y), Offset(s.width, y), p);
        }

      case PolaLatar.diagonal:
        const jarak = 20.0;
        for (var x = -s.height; x < s.width; x += jarak) {
          c.drawLine(Offset(x, 0), Offset(x + s.height, s.height), p);
        }

      case PolaLatar.topografi:
        // Garis kontur: gelombang sinus bertumpuk dengan fase bergeser.
        // Bentuk peta muncul sendiri dari pergeseran itu, tanpa data apa pun.
        final g = Paint()
          ..color = tinta.withValues(alpha: a * 1.2)
          ..strokeWidth = 1.1
          ..style = PaintingStyle.stroke;
        for (var i = 0; i < 22; i++) {
          final path = Path();
          final dasarY = i * 46.0 - 60;
          for (var x = 0.0; x <= s.width; x += 6) {
            final y = dasarY +
                26 * math.sin((x / 150) + i * 0.55) +
                13 * math.sin((x / 61) + i * 1.3);
            x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          c.drawPath(path, g);
        }

      case PolaLatar.grain:
        // Bintik acak berbenih TETAP — kalau benihnya berubah tiap gambar
        // ulang, latarnya berkedip seperti layar rusak.
        final r = math.Random(20260805);
        final isi = Paint()..color = tinta.withValues(alpha: a * 1.5);
        final n = (s.width * s.height / 900).clamp(200, 4000).toInt();
        for (var i = 0; i < n; i++) {
          c.drawCircle(
            Offset(r.nextDouble() * s.width, r.nextDouble() * s.height),
            r.nextDouble() * 1.2 + 0.3,
            isi,
          );
        }

      case PolaLatar.aurora:
        // Tiga bulatan kabur berwarna aksen. Blur besar membuat batasnya
        // hilang, jadi yang tersisa cuma kabut warna.
        final warna = [aksen, C.ungu, C.biru];
        for (var i = 0; i < 3; i++) {
          final cx = s.width * [0.18, 0.85, 0.52][i];
          final cy = s.height * [0.12, 0.38, 0.82][i];
          c.drawCircle(
            Offset(cx, cy),
            s.width * 0.46,
            Paint()
              ..color = warna[i].withValues(alpha: gelap ? 0.16 : 0.13)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 90),
          );
        }

      case PolaLatar.polos:
      case PolaLatar.gradien:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _PolaPainter o) =>
      o.pola != pola || o.tinta != tinta || o.gelap != gelap || o.aksen != aksen;
}

/// Seberapa terangkat sebuah permukaan. Bukan hiasan — makin penting sebuah
/// kartu, makin ia terangkat dari meja.
enum Angkat { rata, rendah, sedang, tinggi }

/// Permukaan kerja. Satu keluarga, banyak watak: padding, radius, warna dasar,
/// dan ketinggian boleh berbeda per jenis block — itulah yang mencegah halaman
/// berubah jadi spreadsheet.
class Paper extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Angkat angkat;
  final double radius;
  final Color? warna;

  /// Garis warna tipis di tepi kiri — penanda jenis yang jauh lebih tenang
  /// daripada mewarnai seluruh kartu.
  final Color? pita;

  /// Gambar kartu ini memakai gaya TERTENTU, bukan gaya yang sedang aktif.
  ///
  /// Hanya untuk pratinjau di halaman Personalitas. Perlu ada karena C bersifat
  /// global dan dibaca saat build: menukar C dari luar lalu mengembalikannya
  /// tidak bekerja, sebab build() milik Paper baru dijalankan framework SESUDAH
  /// pemanggilnya selesai — saat itu C sudah pulih dan seluruh pratinjau tampil
  /// seragam.
  final Gaya? gayaPaksa;

  /// Latar kartu milik pemakai (tahap 5): gradien menggantikan isian gaya,
  /// gambar digambar di bawah isi kartu dan dipotong mengikuti sudutnya.
  /// Warnanya sudah dicampur ke warna kartu oleh pemanggil, supaya teks
  /// kartu tetap terbaca.
  final Gradient? latarGradien;
  final DecorationImage? latarGambar;

  const Paper({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.angkat = Angkat.rendah,
    this.radius = 16,
    this.warna,
    this.pita,
    this.gayaPaksa,
    this.latarGradien,
    this.latarGambar,
  });

  /// Radius akhir: yang diminta pemanggil digeser mengikuti gaya.
  ///
  /// Bukan diganti mentah, melainkan diskalakan terhadap radius baku gaya
  /// editorial (16). Dengan begitu kartu yang sengaja dibuat lebih bulat dari
  /// tetangganya TETAP lebih bulat di gaya mana pun — hubungan antar-kartu
  /// terjaga, bukan diratakan.
  double get _radius {
    final r = C.radius;
    if (r == 0) return 0; // siku ya siku
    if (r >= 999) return 999; // pil — dibatasi ke tinggi kartu oleh C.bentuk
    return radius * (r / 16);
  }

  @override
  Widget build(BuildContext context) {
    if (gayaPaksa != null && gayaPaksa != C.gaya) {
      final gayaLama = C.gaya;
      final modeLama = C.modeDiminta;
      C.pakai(gaya: gayaPaksa);
      final hasil = _gambar();
      C.pakai(gaya: gayaLama, mode: modeLama);
      return hasil;
    }
    return _gambar();
  }

  Widget _gambar() {
    final s = C.spek;
    final r = _radius;
    final dasar = warna ?? C.paper;

    // Kekuatan bayangan per tingkat, sebelum dikalikan watak gaya.
    final (blur, dy, alpha) = switch (angkat) {
      Angkat.rata => (0.0, 0.0, 0.0),
      Angkat.rendah => (8.0, 2.0, C.gelapMode ? 0.30 : 0.035),
      Angkat.sedang => (16.0, 5.0, C.gelapMode ? 0.38 : 0.055),
      Angkat.tinggi => (28.0, 10.0, C.gelapMode ? 0.46 : 0.085),
    };

    final bayang = <BoxShadow>[];
    if (s.bayangKeras) {
      // Benda padat di bawah cahaya keras: bayangannya PINDAHAN bentuk, bukan
      // kabut. Blur nol itulah seluruh isi brutalism.
      if (angkat != Angkat.rata) {
        final j = switch (angkat) {
          Angkat.tinggi => 7.0,
          Angkat.sedang => 5.0,
          _ => 3.5,
        };
        bayang.add(BoxShadow(
          color: C.teks.withValues(alpha: C.gelapMode ? 0.9 : 1.0),
          offset: Offset(j, j),
          blurRadius: 0,
        ));
      }
    } else if (s.bayangGanda) {
      // Bidang lunak: gelap di bawah-kanan, terang di atas-kiri. Kalau salah
      // satunya hilang, benda itu terlihat menempel, bukan mengambang.
      final k = (angkat == Angkat.rata ? 0.45 : 1.0) * s.kuatBayang;
      bayang.addAll([
        BoxShadow(
          color: Colors.black.withValues(alpha: (C.gelapMode ? 0.45 : 0.16) * k),
          offset: Offset(6 * k, 8 * k),
          blurRadius: 18 * k,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: (C.gelapMode ? 0.05 : 0.85) * k),
          offset: Offset(-5 * k, -6 * k),
          blurRadius: 14 * k,
        ),
      ]);
    } else if (s.berpendar) {
      // Pendar neon: warna aksen, jarak nol. Cahaya tak jatuh ke bawah, ia
      // memancar dari tepinya sendiri.
      if (angkat != Angkat.rata) {
        bayang.add(BoxShadow(
          color: C.utama.withValues(alpha: 0.16 * s.kuatBayang),
          blurRadius: 20,
          spreadRadius: -2,
        ));
      }
    } else if (alpha > 0 && s.kuatBayang > 0) {
      bayang.add(BoxShadow(
        color: (s.gradien && !C.gelapMode ? C.utama : Colors.black)
            .withValues(alpha: alpha * s.kuatBayang),
        blurRadius: blur * (s.gradien ? 1.4 : 1),
        offset: Offset(0, dy),
      ));
    }

    // Pengali dari user ditumpuk PALING AKHIR, di atas apa pun yang diputuskan
    // gaya — supaya "matikan bayangan" benar-benar berarti mati, termasuk pada
    // brutalism yang bayangannya padat.
    if (C.kuatBayangUser != 1.0 && bayang.isNotEmpty) {
      for (var i = 0; i < bayang.length; i++) {
        final b = bayang[i];
        bayang[i] = BoxShadow(
          color: b.color.withValues(
              alpha: (b.color.a * C.kuatBayangUser).clamp(0.0, 1.0)),
          offset: b.offset * C.kuatBayangUser,
          blurRadius: b.blurRadius * C.kuatBayangUser,
          spreadRadius: b.spreadRadius,
        );
      }
    }

    // Isian: rata, atau bergradasi untuk gaya yang meniru benda bervolume.
    Gradient? gradien;
    if (s.gradien) {
      gradien = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: C.gelapMode
            ? [_terangkan(dasar, 0.06), dasar]
            : [_terangkan(dasar, 0.05), _gelapkan(dasar, 0.035)],
      );
    }
    // Latar pilihan pemakai menang atas isian gaya.
    if (latarGradien != null) gradien = latarGradien;

    final tepi = C.lebarBorder <= 0
        ? null
        : Border.all(color: C.border, width: C.lebarBorder);

    // Kepadatan pilihan user sudah termasuk di C.padatTambahan.
    final isiPad = padding.add(EdgeInsets.all(C.padatTambahan)) as EdgeInsets;
    final bentuk = C.bentuk(r);

    Widget permukaan = Container(
      padding: isiPad,
      decoration: C.sudutMiring
          // Sudut miring tak bisa dibuat BoxDecoration — ia butuh bentuk, bukan
          // radius. ShapeDecoration dipakai khusus untuk itu.
          ? ShapeDecoration(
              color: gradien == null
                  ? (s.tembus ? dasar.withValues(alpha: C.gelapMode ? 0.42 : 0.55) : dasar)
                  : null,
              gradient: gradien,
              image: latarGambar,
              shadows: bayang.isEmpty ? null : bayang,
              shape: BeveledRectangleBorder(
                borderRadius: BorderRadius.circular(r.clamp(0, 26)),
                side: tepi == null
                    ? BorderSide.none
                    : BorderSide(color: C.border, width: C.lebarBorder),
              ),
            )
          : BoxDecoration(
              color: gradien == null
                  ? (s.tembus ? dasar.withValues(alpha: C.gelapMode ? 0.42 : 0.55) : dasar)
                  : null,
              gradient: gradien,
              image: latarGambar,
              borderRadius: bentuk,
              border: tepi,
              boxShadow: bayang.isEmpty ? null : bayang,
            ),
      child: child,
    );

    // Kaca harus MEMBURAMKAN apa pun di belakangnya. Tanpa BackdropFilter ia
    // cuma kartu setengah bening, dan di atas latar polos perbedaannya nol —
    // itulah kenapa gaya kaca dipasangkan dengan latar bergambar.
    if (s.tembus) {
      permukaan = ClipRRect(
        borderRadius: bentuk,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: permukaan,
        ),
      );
      if (bayang.isNotEmpty) {
        permukaan = DecoratedBox(
          decoration: BoxDecoration(borderRadius: bentuk, boxShadow: bayang),
          child: permukaan,
        );
      }
    }

    // Sorotan tipis di tepi atas: satu garis terang selebar kartu. Inilah yang
    // membuat bidang terbaca sebagai memantulkan cahaya, bukan sekadar berwarna.
    if (s.sorotAtas) {
      permukaan = Stack(
        children: [
          permukaan,
          Positioned(
            left: r * 0.5,
            right: r * 0.5,
            top: 0,
            child: Container(
              height: 1.2,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(1),
                gradient: LinearGradient(colors: [
                  Colors.white.withValues(alpha: 0),
                  Colors.white.withValues(alpha: C.gelapMode ? 0.16 : 0.7),
                  Colors.white.withValues(alpha: 0),
                ]),
              ),
            ),
          ),
        ],
      );
    }

    if (pita != null) {
      permukaan = Stack(
        children: [
          permukaan,
          Positioned(
            left: 0,
            top: r + 2,
            bottom: r + 2,
            child: Container(
              width: C.spek.bayangKeras ? 5 : 3,
              decoration: BoxDecoration(
                color: pita,
                borderRadius: C.spek.bayangKeras
                    ? null
                    : const BorderRadius.horizontal(right: Radius.circular(3)),
              ),
            ),
          ),
        ],
      );
    }

    if (onTap == null) return permukaan;
    return GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: permukaan);
  }

  static Color _terangkan(Color c, double n) =>
      Color.lerp(c, Colors.white, n) ?? c;
  static Color _gelapkan(Color c, double n) =>
      Color.lerp(c, Colors.black, n) ?? c;
}

class Kaca extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsets padding;

  const Kaca({super.key, required this.child, this.radius = 0, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: C.paper.withValues(alpha: C.gelapMode ? 0.82 : 0.74),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: C.border, width: C.lebarBorder),
            ),
            child: child,
          ),
        ),
      );
}

/// Kepala bagian ala majalah: label kecil berjarak lebar, garis tipis menuju
/// tepi, opsional aksi di ujung.
class Seksi extends StatelessWidget {
  final String label;
  final Widget? aksi;
  final EdgeInsets padding;

  const Seksi(this.label,
      {super.key, this.aksi, this.padding = const EdgeInsets.only(bottom: 13, top: 2)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(
          children: [
            Text(label.toUpperCase(), style: kSeksi),
            const SizedBox(width: 11),
            Expanded(child: Container(height: 1, color: C.border)),
            if (aksi != null) ...[const SizedBox(width: 11), aksi!],
          ],
        ),
      );
}

/// Seksi yang bisa DILIPAT — judul selalu terlihat, isinya dibuka kalau perlu.
///
/// ## Kenapa ada
///
/// Halaman Personalitas menggelar sembilan kelompok pilihan sekaligus: tiga
/// belas gaya visual, tujuh sudut, delapan pola latar, dan seterusnya. Kalau
/// semuanya terbuka, halamannya panjang beberapa layar penuh dan kelompok yang
/// letaknya di bawah praktis tak pernah ditemukan — bukan karena tersembunyi,
/// tapi karena orang menyerah menggulir sebelum sampai ke sana.
///
/// Dilipat, seluruh daftar kelompok muat dalam satu layar, dan yang dibuka
/// cuma yang sedang ingin diubah.
///
/// ## Ringkasan wajib
///
/// [ringkas] bukan hiasan: judul sendirian ("Gaya visual") tak memberi tahu apa
/// yang SEDANG berlaku, jadi orang harus membuka satu per satu untuk mengingat
/// pilihannya. Dengan ringkasannya tertulis, keadaan seluruh halaman terbaca
/// tanpa satu ketukan pun.
class Lipat extends StatefulWidget {
  final String judul;

  /// Nilai yang sedang berlaku, ditulis pendek.
  final String ringkas;

  /// Dibangun HANYA saat terbuka — sebagian isi kelompok ini mahal digambar
  /// (tiga belas kartu contoh gaya, masing-masing merender permukaan asli).
  final Widget Function() isi;

  /// Ikon di kiri judul. Bukan hiasan: sembilan baris teks beruntun yang cuma
  /// berbeda katanya sulit dipindai — mata mencari BENTUK lebih cepat daripada
  /// membaca. Dengan ikon, kelompok yang dicari ditemukan tanpa membaca satu
  /// pun judul.
  final IconData ikon;

  final bool awalTerbuka;

  const Lipat({
    super.key,
    required this.judul,
    required this.ringkas,
    required this.isi,
    required this.ikon,
    this.awalTerbuka = false,
  });

  @override
  State<Lipat> createState() => _LipatState();
}

class _LipatState extends State<Lipat> {
  late bool buka = widget.awalTerbuka;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Paper(
          padding: EdgeInsets.zero,
          angkat: buka ? Angkat.sedang : Angkat.rendah,
          pita: buka ? C.utama : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => setState(() => buka = !buka),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                  child: Row(
                    children: [
                      // Petak ikon berwarna aksen — penanda yang bisa dipindai
                      // tanpa membaca. Warnanya menguat saat terbuka, jadi
                      // "yang sedang kubuka" terlihat dari sudut mata.
                      AnimatedContainer(
                        duration: Gerak.sedang,
                        curve: Gerak.luwes,
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: C.utama
                              .withValues(alpha: buka ? 0.16 : 0.08),
                          borderRadius: BorderRadius.circular(C.radius * 0.55),
                        ),
                        child: Icon(widget.ikon,
                            size: 18,
                            color: buka
                                ? C.utama
                                : C.utama.withValues(alpha: 0.75)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.judul, style: kBlockNama),
                            if (widget.ringkas.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(widget.ringkas,
                                  style: kLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: buka ? 0.5 : 0,
                        duration: Gerak.sedang,
                        curve: Gerak.luwes,
                        child: Icon(Icons.expand_more_rounded,
                            size: 22, color: buka ? C.utama : C.samar),
                      ),
                    ],
                  ),
                ),
              ),
          // Bentuk pohonnya TETAP: AnimatedSize selalu ada, yang berganti cuma
          // anaknya. Mengembalikan isi di kedalaman berbeda saat terbuka dan
          // tertutup adalah kesalahan yang sudah dua kali terjadi di aplikasi
          // ini (lihat invarian I2 di SAD) — Flutter membongkar subpohonnya,
          // dan posisi gulir di dalamnya ikut hilang.
              AnimatedSize(
                duration: Gerak.sedang,
                curve: Gerak.luwes,
                alignment: Alignment.topCenter,
                child: buka
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(height: 1, color: C.border),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                            child: widget.isi(),
                          ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      );
}

/// Tombol utama aplikasi.
///
/// Menyusut saat ditekan, dan itu bukan hiasan. Riak sentuh saja tak cukup: ia
/// digambar DI DALAM tombol, jadi mata harus mencarinya. Perubahan ukuran
/// terlihat di tepi tombol — tempat mata sudah berada — dan tanggapannya terasa
/// datang dari benda yang ditekan, bukan dari lapisan warna di atasnya.
class Tombol extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final bool utama;
  final bool sibuk;
  final Color? warna;
  final IconData? ikon;

  /// Melebar penuh mengikuti induknya.
  ///
  /// Bawaannya true karena hampir semua tombol di aplikasi ini duduk di dalam
  /// kolom dan memang harus selebar kartunya. Tapi di dalam Row tanpa Expanded,
  /// lebar tak terhingga itu MEMATIKAN layout — dan di release build ia tak
  /// tampil sebagai galat, melainkan sebagai layar kosong.
  final bool melebar;

  const Tombol(this.label,
      {super.key,
      this.onTap,
      this.utama = false,
      this.sibuk = false,
      this.warna,
      this.ikon,
      this.melebar = true});

  @override
  State<Tombol> createState() => _TombolState();
}

class _TombolState extends State<Tombol> {
  bool tekan = false;

  void _tekan(bool v) {
    if (widget.sibuk || widget.onTap == null) return;
    setState(() => tekan = v);
  }

  @override
  Widget build(BuildContext context) {
    final utama = widget.utama;
    final sibuk = widget.sibuk;
    final ikon = widget.ikon;
    final w = widget.warna ?? C.utama;

    return GestureDetector(
      onTapDown: (_) => _tekan(true),
      onTapUp: (_) => _tekan(false),
      onTapCancel: () => _tekan(false),
      child: AnimatedScale(
        scale: tekan ? 0.965 : 1,
        duration: Gerak.kilat,
        curve: Gerak.luwes,
        child: SizedBox(
      width: widget.melebar ? double.infinity : null,
      child: Material(
        color: utama ? w : w.withValues(alpha: C.gelapMode ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: sibuk ? null : widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: sibuk
                ? Center(
                    child: SizedBox(
                        height: 17,
                        width: 17,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: utama ? Colors.white : w)))
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (ikon != null) ...[
                        Icon(ikon, size: 17, color: utama ? Colors.white : w),
                        const SizedBox(width: 8),
                      ],
                      // Flexible + ellipsis: label yang tak muat dipotong,
                      // bukan meluber. Lebar tombol berubah mengikuti skala
                      // huruf dan lebar layar, jadi "pasti muat" bukan janji
                      // yang bisa ditepati.
                      Flexible(
                        child: Text(widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: uk(14.5),
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                                color: utama ? Colors.white : w)),
                      ),
                    ],
                  ),
          ),
        ),
      ),
        ),
      ),
    );
  }
}

class Bilah extends StatelessWidget {
  final double nilai;
  final Color? warna;
  final double tinggi;
  const Bilah(this.nilai, {super.key, this.warna, this.tinggi = 5});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(tinggi),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: nilai.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: tinggi,
            backgroundColor: C.teks.withValues(alpha: 0.06),
            valueColor: AlwaysStoppedAnimation(warna ?? C.hijau),
          ),
        ),
      );
}

class Pesan extends StatelessWidget {
  final String teks;
  final Color? warna;
  const Pesan(this.teks, {super.key, this.warna});

  @override
  Widget build(BuildContext context) {
    final w = warna ?? C.biru;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: w.withValues(alpha: C.gelapMode ? 0.13 : 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: w.withValues(alpha: 0.55), width: 2.5)),
      ),
      child: Text(teks, style: TextStyle(color: w, fontSize: 13, height: 1.55)),
    );
  }
}

/// Label kecil berlatar — status, hari, kategori.
class Cap extends StatelessWidget {
  final String teks;
  final Color warna;
  final bool padat;
  const Cap(this.teks, this.warna, {super.key, this.padat = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: padat ? 7 : 9, vertical: padat ? 2.5 : 4),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: C.gelapMode ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(teks,
            style: TextStyle(
                fontSize: padat ? 10.5 : 11.5, fontWeight: FontWeight.w600, color: warna)),
      );
}

/// Satu butir daftar dengan INDENTASI GANTUNG.
///
/// Ini yang membedakan daftar yang bersih dari gumpalan teks. Kalau tanda butir
/// cuma ditempel di depan kalimat lalu dibiarkan membungkus sendiri, baris
/// kedua akan lurus dengan tanda butirnya — dan mata kehilangan tepi kiri yang
/// menandai "di sini satu butir dimulai". Dengan tanda butir di kolomnya
/// sendiri, seluruh isi butir rata di satu garis, berapa pun panjangnya.
class Butir extends StatelessWidget {
  final String teks;
  final Color warna;
  final TextStyle? gaya;
  final double jarakBawah;

  const Butir(this.teks, {super.key, required this.warna, this.gaya, this.jarakBawah = 7});

  @override
  Widget build(BuildContext context) {
    final g = gaya ?? kFyiIsi;
    return Padding(
      padding: EdgeInsets.only(bottom: jarakBawah),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Titik disejajarkan dengan garis tengah huruf baris pertama, bukan
          // dengan puncaknya — kalau tidak, ia terlihat melayang di atas teks.
          Container(
            margin: EdgeInsets.only(top: (g.fontSize ?? 14) * (g.height ?? 1.5) / 2 - 2.5),
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(teks, style: g)),
        ],
      ),
    );
  }
}

/// Ornamen tipografis — satu glif raksasa, sangat pudar, di belakang isi.
///
/// Ini jawaban atas layar yang seluruhnya teks TANPA memasukkan gambar: hiasan
/// yang dipakai tetap huruf, cuma diperbesar sampai berubah fungsi jadi bentuk.
/// Alpha-nya sengaja sangat rendah — begitu ia cukup jelas untuk dibaca sebagai
/// karakter, ia mulai bersaing dengan isi dan justru mengotori.
class Ornamen extends StatelessWidget {
  final String glif;
  final Color warna;
  final double ukuran;
  final Alignment posisi;
  final Offset geser;

  const Ornamen(
    this.glif, {
    super.key,
    required this.warna,
    this.ukuran = 96,
    this.posisi = Alignment.topLeft,
    this.geser = Offset.zero,
  });

  @override
  Widget build(BuildContext context) => Align(
        alignment: posisi,
        child: Transform.translate(
          offset: geser,
          child: Text(
            glif,
            style: TextStyle(
              fontSize: ukuran,
              height: 1,
              fontWeight: FontWeight.w700,
              color: warna.withValues(alpha: C.gelapMode ? 0.13 : 0.09),
            ),
          ),
        ),
      );
}

const jarakBlock = SizedBox(height: 14);
const jarakSeksi = SizedBox(height: 30);
