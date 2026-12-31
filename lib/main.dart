import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai.dart';
import 'kunci.dart';
import 'lokasi.dart';
import 'models.dart';
import 'personal.dart';
import 'berkas.dart';
import 'screens/simpan_dokumen.dart';
import 'screens/kunci.dart';
import 'screens/pembuka.dart';
import 'shell.dart';
import 'rekam.dart';
import 'server.dart';
import 'sinkron.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Pembaruan data Workspace v2 yang gagal TIDAK boleh berlanjut ke
  // aplikasi: aplikasi menyimpan di banyak tempat, dan penyimpanan apa pun
  // di atas state kosong menimpa data lama yang masih utuh. Yang tampil cuma
  // penjelasan dan tombol Coba lagi.
  final AppState state;
  try {
    state = await Store.load();
  } on MigrasiGagal catch (e) {
    runApp(GalatMigrasiApp(galat: e, lanjut: mulaiAplikasi));
    return;
  }
  await mulaiAplikasi(state);
}

/// Sisa langkah mulai sesudah state termuat, lalu `runApp`. Dipanggil juga
/// oleh [GalatMigrasiApp] begitu Coba lagi berhasil.
Future<void> mulaiAplikasi(AppState state) async {
  // Hari ini = tanggal HP. Tidak ada tombol yang memajukannya; ia disegarkan
  // di sini dan tiap aplikasi kembali ke depan (lihat AppShell).
  state.tanggal = tanggalKunci(DateTime.now());

  // 8.0.0: Workspace, Koleksi, Sholat, dan Personalitas dibuang. Data
  // milik fitur itu dihapus SEKALI di sini (keputusan Hadi, 21 Nov 2026:
  // "hapus saat update"). Catatan tidak disentuh.
  if (await Store.pangkasFiturLama(state)) await Store.save(state);

  // Susunan folder Catatan berubah di 3.6.0: dari Data/Rekaman/<blok> +
  // Data/Foto/<blok> jadi satu Data/Catatan/<blok>. Berkas lama dipindah di
  // sini, sekali, SEBELUM layar mana pun sempat menunjuk jalur yang lama.
  if (await Store.migrasiFolderCatatan(state)) await Store.save(state);

  // Rekaman yang terputus karena aplikasinya dimatikan paksa didaftarkan
  // kembali di sini. Tanpa ini, berkas berisi puluhan menit kuliah tergeletak
  // di folder tanpa satu pun yang menunjuknya — dan dari sisi pemakainya itu
  // sama saja dengan hilang.
  //
  // Yang MASIH berjalan tak disentuh: layanan perekam memang hidup lebih lama
  // daripada layarnya, jadi penanda yang ada lebih sering berarti "masih
  // merekam" daripada "terputus". Layar Catatan yang menyambungnya kembali.
  final jalan = await Rekam.jalan();
  final pulih = jalan
      ? null
      : await Store.pulihkanRekaman(state, sedangJalan: false);

  // Lalu sapu apa pun yang tertinggal di folder blok tapi belum dikenal —
  // termasuk berkas yang disalin sendiri dari komputer. Berkas yang sedang
  // direkam dikecualikan: ukurannya masih bertambah.
  final tanda = jalan ? await Store.bacaTandaRekam() : null;

  // Blok yang terlanjur bernama sama dipisah SEBELUM foldernya disapu: sapuan
  // atas folder bersama mendaftarkan rekaman yang sama ke dua blok.
  try {
    await Store.pisahkanBlokKembar(state, kecualiId: {?tanda?.blokId});
  } catch (_) {}

  await Store.sapuBerkasYatim(state, kecuali: tanda?.jalur);

  // Pasangannya: entri yang berkasnya sudah dipindah atau dihapus sendiri
  // dibuang, supaya daftar di layar selalu sama dengan isi foldernya. Hanya
  // menyentuh blok yang FOLDERNYA ADA — folder yang tak terbaca berarti
  // aplikasi sedang tak tahu apa-apa, dan tak tahu bukan alasan menghapus.
  await Store.sapuEntriHantu(state, kecuali: tanda?.jalur);

  // Lalu blok Catatan yang FOLDERNYA sudah tidak ada (dihapus atau dipindah
  // lewat file manager): keputusan pemiliknya, catatan itu ikut hilang dari
  // aplikasi, tetapi diarsipkan dulu ke Data/Arsip-lama. SESUDAH
  // sapuEntriHantu, yang hanya menyapu atribut di folder yang ADA. Blok yang
  // sedang direkam dikecualikan. Gagal apa pun tak boleh menahan aplikasi.
  var catatanDiarsip = 0;
  try {
    catatanDiarsip = await Store.sapuCatatanHilang(
      state,
      kecualiId: {?tanda?.blokId},
    );
  } catch (_) {}

  // Personalisasi dimuat SEBELUM runApp: menerapkannya setelah bingkai pertama
  // akan membuat aplikasi berkedip dari tema bawaan ke tema pilihan.
  Personal.fromJson(state.settings.personal);
  Personal.terapkan();

  await AI.muat();
  await Server.muat();
  // Sesudah semua sapuan di atas, supaya yang dikirim adalah daftar yang
  // sudah rapi. Tidak ditunggu, dan diam kalau HP ini belum masuk ke web.
  unawaited(Sinkron.pasang(state));
  // Tidak ditunggu: menghidupkan lagi perekam lokasi yang sempat dimatikan
  // sistem tak boleh menahan layar pertama. Tidak berbuat apa-apa kalau HP ini
  // belum disambungkan.
  unawaited(Lokasi.segarkan().then((_) {}, onError: (_) {}));

  runApp(
    App(state: state, rekamanPulih: pulih, catatanDiarsip: catatanDiarsip),
  );
}

/// Layar satu-satunya saat pembaruan data Workspace v2 gagal, atau saat
/// `state.json` ada tapi tak bisa dibaca ([StateTakTerbaca]).
///
/// Tidak menyimpan apa pun. Coba lagi memanggil `Store.load` lagi: kalau
/// berhasil, [lanjut] meneruskan ke aplikasi; kalau masih gagal, galat yang
/// baru ditampilkan.
class GalatMigrasiApp extends StatefulWidget {
  final MigrasiGagal galat;
  final Future<void> Function(AppState) lanjut;

  const GalatMigrasiApp({super.key, required this.galat, required this.lanjut});

  @override
  State<GalatMigrasiApp> createState() => _GalatMigrasiAppState();
}

class _GalatMigrasiAppState extends State<GalatMigrasiApp> {
  late MigrasiGagal _galat = widget.galat;
  bool _sibuk = false;

  Future<void> _cobaLagi() async {
    setState(() => _sibuk = true);
    final AppState s;
    try {
      s = await Store.load();
    } on MigrasiGagal catch (e) {
      if (mounted) {
        setState(() {
          _galat = e;
          _sibuk = false;
        });
      }
      return;
    }
    await widget.lanjut(s);
    if (mounted) setState(() => _sibuk = false);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Personal Daily Record',
    theme: buildTheme(),
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
          children: [
            // Judulnya ikut jenis galat: migrasi yang gagal, atau
            // state.json yang ada tapi tak bisa dibaca (StateTakTerbaca).
            // Penanganannya sama: tak ada yang disimpan.
            Text(_galat.judul, style: kJudul),
            const SizedBox(height: 12),
            Text(
              'Data lama tidak diubah. Tutup aplikasi lalu buka lagi untuk '
              'mencoba ulang.',
              style: kIsi,
            ),
            const SizedBox(height: 24),
            // Tombol SEBELUM rincian: rincian galat berkas bisa panjang
            // sekali (jalur lengkap), dan tombol yang terdorong ke luar
            // layar terasa seperti tak ada.
            Tombol(
              'Coba lagi',
              ikon: Icons.refresh_rounded,
              utama: true,
              sibuk: _sibuk,
              onTap: _cobaLagi,
            ),
            const SizedBox(height: 24),
            Text('Rincian: ${_galat.sebab}', style: kRedup),
          ],
        ),
      ),
    ),
  );
}

class App extends StatefulWidget {
  final AppState state;

  /// Nama blok tempat rekaman terputus berhasil dipulihkan, atau null.
  /// Dikabarkan sekali sesudah aplikasi tampil.
  final String? rekamanPulih;

  /// Jumlah blok Catatan yang dikeluarkan saat aplikasi dibuka karena
  /// foldernya tidak ada. Dikabarkan sekali sesudah aplikasi tampil.
  final int catatanDiarsip;

  const App({
    super.key,
    required this.state,
    this.rekamanPulih,
    this.catatanDiarsip = 0,
  });

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  /// Layar pembuka sudah lewat untuk sesi ini.
  ///
  /// Hidup di memori saja, tak pernah disimpan — persis seperti [Kunci.terbuka].
  /// Itu memang yang diinginkan: pembuka muncul tiap kali aplikasi benar-benar
  /// dijalankan, bukan sekali seumur pemasangan.
  ///
  /// Sejak 2.6.1 ia juga dikembalikan ke false saat aplikasi DITINGGALKAN,
  /// bukan cuma saat prosesnya benar-benar mati. Android jarang membunuh
  /// aplikasi yang baru saja ditekan tombol home-nya, jadi tanpa itu layar
  /// pembuka praktis cuma terlihat sekali sesudah HP dinyalakan.
  bool _pembukaLewat = false;

  /// Navigator akar: dipakai layar simpan dokumen dan kabar sesudah mulai.
  ///
  /// Diperlukan karena `context` milik state ini berada DI ATAS [MaterialApp],
  /// jadi tak ada Navigator di atasnya dan `showDialog` dengan context itu
  /// tak punya tempat memasang dialognya.
  final _nav = GlobalKey<NavigatorState>();

  /// Sedang menampilkan layar impor. Penjaga dari dua layar yang menumpuk:
  /// `resumed` bisa datang beberapa kali beruntun, dan tanpa ini berkas yang
  /// sama membuka dua layar sekaligus.
  bool _imporTampil = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _terapkanTema();
    // Peluncuran DINGIN lewat lembar berbagi: intent-nya sudah tiba di
    // onCreate, jauh sebelum mesin Dart ada. Ditanyakan sesudah bingkai
    // pertama supaya Navigator-nya sudah terpasang.
    WidgetsBinding.instance.addPostFrameCallback((_) => _periksaBagian());
    // Kabar pemulihan menunggu sampai ada Scaffold yang bisa menampungnya.
    if (widget.rekamanPulih != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _kabarPulih());
    }
    if (widget.catatanDiarsip > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _kabarDiarsip());
    }
    // Aplikasi yang benar-benar ditutup selalu mulai terkunci: Kunci.terbuka
    // hidup di memori saja dan tak pernah ikut tersimpan.
    Kunci.terbuka = !widget.state.settings.adaKunci;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Mengunci lagi sesudah aplikasi ditinggalkan cukup lama, dan memasang
  /// kembali layar pembuka begitu ditinggalkan sama sekali.
  ///
  /// Dua kejadian yang berbeda dipisah dengan sengaja untuk KUNCI. `paused`
  /// cuma MENCATAT kapan ditinggalkan; `resumed` yang MEMUTUSKAN, karena hanya
  /// di sanalah lama kepergian benar-benar diketahui.
  ///
  /// Layar pembuka tak butuh pemisahan itu — ia tak punya masa tenggang, jadi
  /// keputusannya diambil langsung di `paused`.
  ///
  /// Yang dijaga [Kunci.dialogSistem]: dialog sidik jari dan pemilih galeri
  /// sama-sama membuat Android melaporkan `paused`, padahal user sedang
  /// menjawab permintaan kita sendiri. Menghitungnya sebagai kepergian membuat
  /// sidik jari mengunci ulang aplikasi yang baru saja dibukanya — dan layar
  /// kunci lalu meminta sidik jari lagi, tanpa ujung. Penjagaan yang sama
  /// dipakai layar pembuka: memilih nada alarm tak boleh berakhir dengan
  /// bilah pemuatan.
  @override
  void didChangeAppLifecycleState(AppLifecycleState keadaan) {
    // Bukan kepergian, jadi kunci tak disentuh.
    if (Kunci.dialogSistem) return;

    if (keadaan == AppLifecycleState.paused ||
        keadaan == AppLifecycleState.hidden) {
      Kunci.tandaiDitinggal();
      // Disetel di sini, BUKAN saat kembali. Menyetelnya di `resumed` berarti
      // bingkai pertama sesudah kembali sempat menggambar isi aplikasi
      // sebelum layar pembuka menimpanya — kedipan yang justru lebih
      // mengganggu daripada tak ada layar pembuka sama sekali.
      if (_pembukaLewat) setState(() => _pembukaLewat = false);
    } else if (keadaan == AppLifecycleState.resumed) {
      if (Kunci.terbuka && Kunci.perluKunciLagi(widget.state.settings)) {
        setState(() => Kunci.terbuka = false);
      }
      // Aplikasi sudah berjalan lalu dibagi berkas: Android memakai ulang
      // Activity-nya (singleTop), jadi yang terjadi cuma `resumed`.
      _periksaBagian();
    }
  }

  /// Ambil berkas yang dibagikan dari luar, kalau ada, lalu tawarkan impornya.
  ///
  /// Sisi Kotlin MENGOSONGKAN titipannya begitu diambil — kalau tidak, berkas
  /// yang sama ditawarkan lagi tiap kali aplikasi kembali ke depan, dan orang
  /// mengimpornya berkali-kali tanpa sadar.
  ///
  /// Dijaga [Kunci.terbuka]: berkas dari luar tak boleh menerobos layar kunci.
  Future<void> _periksaBagian() async {
    if (_imporTampil || !Kunci.terbuka) return;

    // Dokumen didahulukan, dan keduanya tak pernah menunggu bersamaan —
    // sisi Android memilah berdasarkan jenis berkasnya sebelum menitipkan.
    final dok = await BerkasMasuk.menunggu();
    if (dok != null) {
      final nav = _nav.currentState;
      if (nav == null || !mounted) return;
      _imporTampil = true;
      await nav.push(
        MaterialPageRoute(
          builder: (_) => SimpanDokumenScreen(
            state: widget.state,
            nama: dok.nama,
            ukuran: dok.ukuran,
            onSelesai: () => setState(() {}),
          ),
        ),
      );
      _imporTampil = false;
    }
  }

  /// Beri tahu bahwa rekaman yang terputus berhasil diselamatkan.
  ///
  /// Penting diberitahukan, bukan diam-diam: kalau rekamannya muncul begitu
  /// saja tanpa penjelasan, yang pertama dikira orang adalah aplikasinya
  /// merekam sendiri tanpa diminta.
  void _kabarPulih() {
    final ctx = _nav.currentContext;
    if (ctx == null || !mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(
          'Rekaman yang terputus di "${widget.rekamanPulih}" berhasil '
          'diselamatkan. Durasinya perkiraan.',
        ),
      ),
    );
  }

  /// Beri tahu bahwa blok Catatan dikeluarkan karena foldernya tidak ada.
  ///
  /// Diberitahukan, bukan diam-diam: catatan yang lenyap dari daftar tanpa
  /// penjelasan terbaca seperti data yang rusak.
  void _kabarDiarsip() {
    final ctx = _nav.currentContext;
    if (ctx == null || !mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(teksCatatanDiarsip(widget.catatanDiarsip)),
      ),
    );
  }

  /// Palet dibaca saat build (bukan lewat InheritedWidget), jadi mengubah tema
  /// berarti menerapkan palet lalu membangun ulang dari akar.
  void _terapkanTema() {
    // Sumber kebenarannya Personal; Settings tak lagi menyimpan
    // salinan mode, aksen, dan garis tepi.
    Personal.terapkan();
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: C.gelapMode
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: C.bg,
        systemNavigationBarIconBrightness: C.gelapMode
            ? Brightness.light
            : Brightness.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Personal Daily Record',
    theme: buildTheme(),
    debugShowCheckedModeBanner: false,
    // Berlaku ke SETIAP daftar di aplikasi sekaligus. Dipasang di sini,
    // bukan disebar satu per satu di tiap ListView — satu yang terlewat
    // akan terasa berbeda tanpa ada yang tahu kenapa.
    scrollBehavior: const GulirLuwes(),
    navigatorKey: _nav,
    home: _gerbang(),
  );

  /// Dua gerbang berurutan sebelum aplikasi sungguhan.
  ///
  /// ```
  /// terkunci?      -> layar PIN
  /// belum lewat?   -> layar pembuka (bilah + tips)
  /// selebihnya     -> AppShell
  /// ```
  ///
  /// Urutannya bukan sembarang. Kunci PALING DULU: tak ada gunanya menampilkan
  /// tips penggunaan kepada orang yang belum tentu berhak masuk. Pembuka
  /// sesudahnya karena ia muncul tiap kali dibuka.
  ///
  /// Ditulis sebagai penggantian isi `home`, bukan tumpukan Navigator, dengan
  /// alasan yang sama seperti layar kunci: pratinjau aplikasi di daftar tugas
  /// Android memotret apa yang TERGAMBAR, bukan apa yang bisa disentuh — jadi
  /// lapisan yang menumpang masih membocorkan isi di belakangnya.
  Widget _gerbang() {
    if (!Kunci.terbuka) {
      return KunciScreen(
        settings: widget.state.settings,
        mode: ModeKunci.buka,
        onLolos: (_) => setState(Kunci.buka),
      );
    }

    // Nol berarti layar pembukanya tak dibuka sama sekali, bukan dibuka
    // sekejap. Membukanya lalu menutupnya seketika menghasilkan kerlip yang
    // justru lebih mengganggu daripada jedanya sendiri.
    if (!_pembukaLewat && widget.state.settings.pembukaMs > 0) {
      return PembukaScreen(
        onSelesai: () => setState(() => _pembukaLewat = true),
        lamaMs: widget.state.settings.pembukaMs,
        tips: widget.state.settings.pembukaTips,
        teksSendiri: widget.state.settings.pembukaTeks,
      );
    }

    return AppShell(
      state: widget.state,
      onTema: () => setState(_terapkanTema),
    );
  }
}
