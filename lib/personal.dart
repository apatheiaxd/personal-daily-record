import 'dart:ui' show Color;

import 'theme.dart';

/// Semua yang berkaitan dengan HIASAN, terpisah dari data kerja.
///
/// Dipisah dari Settings dengan sengaja. Setting adalah keputusan yang dibuat
/// sekali lalu dilupakan (interval, jam aktif); personalisasi adalah tempat
/// orang bermain-main berkali-kali. Menumpuk keduanya membuat yang pertama
/// sulit ditemukan dan yang kedua terasa seperti panel administrasi.
class Personal {
  // ── tampilan aplikasi ─────────────────────────────────────────────────
  static Gaya gaya = Gaya.editorial;
  static ModeTema mode = ModeTema.terang;
  static Aksen aksen = Aksen.oranye;
  static GayaBorder border = GayaBorder.halus;
  static Sudut sudut = Sudut.ikutGaya;
  static Kepadatan kepadatan = Kepadatan.normal;
  static double skalaHuruf = 1.0;
  static double kuatBayang = 1.0;

  // ── warna pilihan sendiri ─────────────────────────────────────────────
  //
  // null = **ikut gaya**, bukan "belum diisi".
  //
  // Disimpan sebagai int ARGB di berkas, bukan nama warna: daftar nama akan
  // basi begitu ada satu warna ditambah atau dihapus, sedangkan angka tetap
  // terbaca selamanya.
  //
  // Ketiganya BERSANDAR pada gaya, tidak menggantikannya — teks, aksen, dan
  // bayangan tetap datang dari gaya. Yang boleh diganti hanya tiga permukaan
  // besar yang paling terasa: latar halaman, badan kartu, dan garis tepi.
  static int? warnaLatar;
  static int? warnaKartu;
  static int? warnaTepi;

  static Map<String, dynamic> toJson() => {
    'gaya': gaya.name,
    'mode': mode.name,
    'aksen': aksen.name,
    'border': border.name,
    'sudut': sudut.name,
    'kepadatan': kepadatan.name,
    'skalaHuruf': skalaHuruf,
    'kuatBayang': kuatBayang,
    'warnaLatar': warnaLatar,
    'warnaKartu': warnaKartu,
    'warnaTepi': warnaTepi,
    'pola': LatarCfg.pola.name,
    'album': LatarCfg.album,
    'detikGanti': LatarCfg.detikGanti,
    'redup': LatarCfg.redup,
  };

  /// Membaca dengan longgar: satu nilai tak dikenal (mis. gaya yang dihapus di
  /// versi berikutnya) tak boleh membuat seluruh personalisasi hilang.
  static void fromJson(Map<String, dynamic> j) {
    // `T extends Enum` itu WAJIB, bukan kerapian. `Enum.name` adalah extension
    // getter, dan extension diselesaikan saat kompilasi — memanggilnya lewat
    // `dynamic` gagal saat berjalan dengan NoSuchMethodError. Versi pertama
    // fungsi ini memakai `(e as dynamic).name`, dan akibatnya seluruh
    // personalisasi diam-diam kembali ke bawaan tiap aplikasi dibuka.
    T pilih<T extends Enum>(List<T> semua, dynamic nama, T bawaan) {
      for (final e in semua) {
        if (e.name == nama) return e;
      }
      return bawaan;
    }

    gaya = pilih(Gaya.values, j['gaya'], Gaya.editorial);
    mode = pilih(ModeTema.values, j['mode'], ModeTema.terang);
    aksen = pilih(Aksen.values, j['aksen'], Aksen.oranye);
    border = pilih(GayaBorder.values, j['border'], GayaBorder.halus);
    sudut = pilih(Sudut.values, j['sudut'], Sudut.ikutGaya);
    kepadatan = pilih(Kepadatan.values, j['kepadatan'], Kepadatan.normal);
    skalaHuruf = (j['skalaHuruf'] as num?)?.toDouble() ?? 1.0;
    kuatBayang = (j['kuatBayang'] as num?)?.toDouble() ?? 1.0;

    // Tak ada `?? bawaan` di sini dengan sengaja: null memang nilai yang sah
    // ("ikut gaya"), jadi berkas lama yang belum punya kunci ini akan terbaca
    // sebagai "ikut gaya" — persis seperti sebelum fitur ini ada.
    warnaLatar = (j['warnaLatar'] as num?)?.toInt();
    warnaKartu = (j['warnaKartu'] as num?)?.toInt();
    warnaTepi = (j['warnaTepi'] as num?)?.toInt();

    LatarCfg.pola = pilih(PolaLatar.values, j['pola'], PolaLatar.gradien);
    LatarCfg.album =
        (j['album'] as List?)?.map((e) => e.toString()).toList() ?? [];
    LatarCfg.detikGanti = (j['detikGanti'] as num?)?.toInt() ?? 30;
    LatarCfg.redup = (j['redup'] as num?)?.toDouble() ?? 0.35;

    // Kunci lama tutorialSelesai, urutanHalaman, halamanAwal, dan gayaUsap
    // tak dibaca lagi sejak 8.0.0 (tinggal satu halaman): diabaikan dan
    // hilang saat berkas ditulis ulang.
  }

  /// Terapkan ke sistem desain. Dipanggil saat mulai dan tiap kali berubah.
  static void terapkan() => C.pakai(
    mode: mode,
    aksen: aksen,
    border: border,
    gaya: gaya,
    sudut: sudut,
    kepadatan: kepadatan,
    skalaHuruf: skalaHuruf,
    kuatBayang: kuatBayang,
    // Dibungkus record supaya null benar-benar sampai sebagai NILAI —
    // lihat catatan di C.pakai.
    warnaLatar: (nilai: warnaLatar == null ? null : Color(warnaLatar!)),
    warnaKartu: (nilai: warnaKartu == null ? null : Color(warnaKartu!)),
    warnaTepi: (nilai: warnaTepi == null ? null : Color(warnaTepi!)),
  );
}
