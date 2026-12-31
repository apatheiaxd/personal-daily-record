import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'models.dart';

/// Kunci aplikasi: PIN milik aplikasi ini sendiri, dengan sidik jari sebagai
/// jalan pintas.
///
/// ## Apa yang dilindunginya, dan apa yang tidak
///
/// Yang dilindungi: catatan harianmu dari orang yang memegang HP-mu saat tidak
/// terkunci — teman yang meminjam, adik yang penasaran, layar yang terlihat di
/// meja. Itu ancaman yang nyata dan sehari-hari.
///
/// Yang TIDAK dilindungi: berkas datanya sendiri. Snapshot harian tetap JSON
/// biasa di penyimpanan aplikasi, dan siapa pun yang bisa membaca penyimpanan
/// itu — HP yang di-root, cadangan yang disalin keluar — bisa membacanya tanpa
/// menyentuh kunci ini sama sekali. Kunci ini pintu, bukan brankas. Mengatakan
/// sebaliknya akan membuat orang menyimpan hal yang tak seharusnya ia simpan di
/// sini.
///
/// ## Kenapa PIN-nya diaduk
///
/// Yang tersimpan bukan PIN-nya, tapi sidiknya. Alasannya BUKAN karena berkas
/// itu rahasia — lihat paragraf di atas, ia tidak rahasia. Alasannya karena
/// orang memakai PIN yang sama di tempat lain yang jauh lebih berharga: kartu
/// ATM, kunci layar. PIN yang tergeletak sebagai angka di sebuah berkas adalah
/// hadiah bagi siapa pun yang menemukannya, dan kerugiannya terjadi di luar
/// aplikasi ini.
class Kunci {
  static const _ch = MethodChannel('workspace/native');

  /// Berapa kali sidik diaduk ulang.
  ///
  /// PIN empat angka cuma punya sepuluh ribu kemungkinan — mencobanya satu per
  /// satu itu pekerjaan sekejap kalau tiap percobaan cuma satu kali aduk.
  /// Pengulangan membuat tiap percobaan mahal, jadi menebak habis-habisan jadi
  /// mahal juga. Angkanya dipilih supaya membuka terasa seketika di HP kentang
  /// (di bawah sepersepuluh detik) tapi menebak sepuluh ribu kemungkinan tidak.
  static const _putaran = 60000;

  static final _acak = Random.secure();

  /// Sedang terbuka? Hanya hidup selama aplikasi berjalan — tak pernah
  /// disimpan, jadi aplikasi yang benar-benar ditutup selalu mulai terkunci.
  static bool terbuka = false;

  /// Kapan aplikasi terakhir ditinggalkan. Dipakai menghitung masa tenggang.
  static DateTime? _ditinggal;

  /// Sedang membuka dialog milik SISTEM yang KITA sendiri yang memanggilnya.
  ///
  /// Ini penyebab sebenarnya dari "sidik jari looping". Dialog sidik jari,
  /// pemilih galeri, dan pemilih berkas sama-sama membuat Android melaporkan
  /// aplikasi ini `paused` — padahal user tidak ke mana-mana, ia justru sedang
  /// menjawab permintaan kita.
  ///
  /// Tanpa penanda ini rantainya begini: prompt sidik jari muncul → Android
  /// bilang `paused` → dicatat sebagai "ditinggalkan" → prompt selesai →
  /// `resumed` → masa tenggang dianggap lewat → dikunci lagi → layar kunci
  /// meminta sidik jari lagi → prompt muncul lagi. Tak ada ujungnya. Dengan
  /// jeda "Langsung" (0 detik) ia terjadi SETIAP kali; dengan jeda 30 detik ia
  /// terjadi tiap kali user butuh waktu agak lama menempelkan jarinya.
  static bool dialogSistem = false;

  /// Jalankan sesuatu yang memunculkan dialog sistem, dengan jeda hidup-mati
  /// yang benar.
  ///
  /// Benderanya diturunkan TERLAMBAT dengan sengaja: peristiwa `resumed` tiba
  /// dari Android beberapa saat SESUDAH future ini selesai. Menurunkannya
  /// seketika berarti menurunkannya tepat sebelum ia dibutuhkan, dan bug-nya
  /// kembali persis seperti semula.
  static Future<T> lewatDialogSistem<T>(Future<T> Function() jalankan) async {
    dialogSistem = true;
    try {
      return await jalankan();
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 1500), () {
        dialogSistem = false;
      });
    }
  }

  /// Tandai aplikasi sudah terbuka, dan LUPAKAN jejak kepergian terakhir.
  ///
  /// Melupakannya itu wajib. Kalau tidak, jejak lama dari sebelum dibuka masih
  /// tersimpan, dan `resumed` berikutnya membacanya sebagai kepergian panjang
  /// yang baru saja terjadi — lalu mengunci ulang aplikasi yang baru sedetik
  /// lalu dibuka.
  static void buka() {
    terbuka = true;
    _ditinggal = null;
  }

  static String garamBaru() {
    final b = List<int>.generate(16, (_) => _acak.nextInt(256));
    return base64Url.encode(b);
  }

  /// Sidik dari garam + PIN.
  ///
  /// Ditulis sinkron dan sengaja lambat. Di UI ia dipanggil dari dalam
  /// [Future], jadi bingkainya tetap jalan; yang tak boleh adalah ia jadi cepat.
  static String sidik(String pin, String garam) {
    // List<int>, bukan Uint8List: utf8.encode memberi Uint8List sedangkan
    // Digest.bytes memberi List<int> biasa, dan variabel yang bertipe sempit
    // menolak yang kedua.
    List<int> h = utf8.encode('$garam|$pin');
    for (var i = 0; i < _putaran; i++) {
      h = sha256.convert(h).bytes;
    }
    return base64Url.encode(h);
  }

  /// PIN ini cocok dengan yang tersimpan?
  ///
  /// Pembandingannya memakan waktu yang sama untuk PIN yang salah di angka
  /// pertama maupun di angka terakhir. Lewat layar sentuh selisih sekian
  /// mikrodetik memang mustahil diukur — ini kebiasaan, bukan pertahanan, dan
  /// kebiasaan yang benar lebih murah daripada memutuskannya ulang tiap kali.
  static bool cocok(String pin, Settings s) {
    if (!s.adaKunci) return true;
    return _samaPersis(sidik(pin, s.pinGaram), s.pinSidik);
  }

  /// Sama seperti [cocok], tapi pengadukannya dikerjakan di isolate lain.
  ///
  /// Pengadukan sengaja lambat — itu gunanya. Di isolate utama, "sengaja
  /// lambat" berarti bingkai berhenti dan papan tombolnya membeku tepat saat
  /// user menekan angka terakhir, yang terbaca sebagai aplikasi hang, bukan
  /// sebagai keamanan.
  static Future<bool> cocokAsync(String pin, Settings s) async {
    if (!s.adaKunci) return true;
    final garam = s.pinGaram;
    final coba = await Isolate.run(() => sidik(pin, garam));
    return _samaPersis(coba, s.pinSidik);
  }

  static bool _samaPersis(String a, String b) {
    if (a.length != b.length) return false;
    var beda = 0;
    for (var i = 0; i < a.length; i++) {
      beda |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return beda == 0;
  }

  /// Pasang PIN baru. Garamnya ikut diganti — garam lama dengan PIN baru berarti
  /// dua sidik berbeda yang lahir dari sumber acak yang sama.
  static Future<void> pasang(Settings s, String pin) async {
    final garam = garamBaru();
    s.pinGaram = garam;
    s.pinSidik = await Isolate.run(() => sidik(pin, garam));
    buka();
  }

  static void lepas(Settings s) {
    s.pinSidik = '';
    s.pinGaram = '';
    s.sidikJari = false;
    buka();
  }

  // ── masa tenggang ───────────────────────────────────────────────────────

  static void tandaiDitinggal() => _ditinggal = DateTime.now();

  /// Perlu dikunci lagi saat kembali?
  ///
  /// Dipanggil saat aplikasi kembali ke depan. Kalau jeda perginya masih di
  /// dalam masa tenggang, ia dibiarkan terbuka — memilih satu gambar dari
  /// galeri tak seharusnya menuntut PIN diketik ulang.
  static bool perluKunciLagi(Settings s) {
    if (!s.adaKunci) return false;
    final t = _ditinggal;
    if (t == null) return true;
    return DateTime.now().difference(t).inSeconds >= s.kunciSetelahDetik;
  }

  // ── sidik jari ──────────────────────────────────────────────────────────

  /// Perangkat ini punya sidik jari (atau wajah) yang sudah terdaftar?
  ///
  /// Ditanyakan, bukan diasumsikan: menawarkan sakelar yang tak akan pernah
  /// bekerja lebih buruk daripada tak menawarkannya sama sekali.
  static Future<bool> adaSidikJari() async {
    try {
      return await _ch.invokeMethod<bool>('biometrikAda') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Minta sidik jari. true = benar orangnya.
  ///
  /// Gagal, dibatalkan, dan tak tersedia semuanya jatuh ke false — dari sisi
  /// pemanggil ketiganya sama artinya: pintu tidak dibuka, silakan pakai PIN.
  static Future<bool> mintaSidikJari() => lewatDialogSistem(() async {
        try {
          return await _ch.invokeMethod<bool>('biometrikMinta', {
                'judul': 'Buka Personal Daily Record',
                'batal': 'Pakai PIN',
              }) ??
              false;
        } catch (_) {
          return false;
        }
      });
}
