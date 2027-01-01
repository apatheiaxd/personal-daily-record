// Uji render — dipakai untuk MENANGKAP exception yang di release build hanya
// tampil sebagai layar kosong (Flutter menelan error build jadi ruang hampa,
// bukan layar merah seperti di mode debug).
//
// path_provider dipalsukan supaya test bisa jalan tanpa perangkat.
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:workspace/hitung.dart';
import 'package:workspace/kunci.dart';
import 'package:workspace/main.dart' show App, GalatMigrasiApp;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:workspace/migrasi_workspace.dart';
import 'package:workspace/models.dart';
import 'package:workspace/personal.dart';
import 'package:workspace/rekam.dart';
import 'package:workspace/money.dart';
import 'package:workspace/berkas.dart';
import 'package:workspace/screens/simpan_dokumen.dart';
import 'package:workspace/screens/catatan.dart';
import 'package:workspace/screens/faq.dart';
import 'package:workspace/screens/about.dart';
import 'package:workspace/screens/pembuka.dart';
import 'package:workspace/shell.dart';
import 'package:workspace/store.dart';
import 'package:workspace/theme.dart';
import 'package:workspace/tips.dart';
import 'package:workspace/todo.dart';
import 'package:workspace/widgets/dialog_reset.dart';
import 'package:workspace/screens/settings.dart';

/// Anak ber-State untuk memeriksa apakah pembungkusnya mempertahankan isinya.
///
/// [nilai] hanya hidup di State. Kalau Flutter membongkar cabang ini dan
/// membangunnya ulang, nilainya kembali nol — dan itulah tanda yang dicari.
class _Penanda extends StatefulWidget {
  const _Penanda();

  @override
  State<_Penanda> createState() => _PenandaState();
}

class _PenandaState extends State<_Penanda> {
  int nilai = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => nilai++),
    behavior: HitTestBehavior.opaque,
    child: Center(
      child: Text('nilai $nilai', textDirection: TextDirection.ltr),
    ),
  );
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  final String dir;
  _FakePathProvider(this.dir);

  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
  @override
  Future<String?> getTemporaryPath() async => dir;
  @override
  Future<String?> getExternalStoragePath() async => dir;
}

/// Daftar dengan gulir terpanjang yang sedang ada di layar.
///
/// Sengaja sebuah FUNGSI, bukan nilai yang disimpan: uji kehilangan-gulir
/// justru menguji apakah State-nya bertahan, jadi ia harus dicari ulang tiap
/// kali dibaca. State lama yang sudah dibuang masih memegang angka gulir
/// terakhirnya dan akan menjawab dengan jujur — tentang dirinya, bukan tentang
/// yang sekarang tampil.
/// Buka satu seksi Personalitas supaya halamannya benar-benar panjang.
///
/// Sejak 3.0.0 seluruh seksi TERTUTUP saat halaman dibuka, dan itu memang
/// tujuannya. Tapi uji kehilangan-gulir butuh halaman yang lebih tinggi dari
/// layarnya — jadi seksi paling gemuk (tiga belas kartu contoh gaya) dibuka
/// dulu, bukan dengan mengandalkan halaman yang kebetulan panjang.
Future<void> bukaSeksiGaya(WidgetTester tester) async {
  await tester.tap(find.text('Gaya visual'));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

ScrollableState? cariDaftarTerpanjang(WidgetTester tester) {
  ScrollableState? hasil;
  for (final e in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    if (!e.position.haveDimensions) continue;
    if (hasil == null ||
        e.position.maxScrollExtent > hasil.position.maxScrollExtent) {
      hasil = e;
    }
  }
  return hasil;
}

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ws_test');
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);
    // Store menyimpan folder datanya di cache statis — wajar di aplikasi
    // sungguhan (foldernya tak pernah berubah), tapi di uji tiap test punya
    // folder sementara sendiri. Tanpa dilupakan, semua test sesudah yang
    // pertama menulis ke folder milik test pertama yang sudah dihapus.
    Store.lupakanFolder();
  });

  tearDown(() {
    // Windows mengunci berkas yang masih dipegang proses. Penyimpanan state
    // berjalan async dan bisa belum selesai saat uji berakhir — folder
    // sementara yang tak terhapus bukan kegagalan uji, cuma sampah di %TEMP%.
    try {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    } catch (_) {}
  });


  testWidgets('setiap gaya visual ter-render tanpa exception', (tester) async {
    // Gaya mengubah decoration Paper secara mendasar (gradien, bayangan ganda,
    // BackdropFilter). Satu gaya yang melempar exception akan tampil sebagai
    // layar kosong di release, persis seperti bug Row/stretch dulu — jadi
    // semuanya dijalankan, bukan cuma yang bawaan.
    for (final g in Gaya.values) {
      C.pakai(gaya: g);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Latar(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: Paper(
                angkat: Angkat.tinggi,
                pita: C.utama,
                child: Text('uji ${g.spek.label}', style: kIsi),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.takeException(),
        isNull,
        reason: 'gaya ${g.name} melempar exception',
      );
      expect(
        find.text('uji ${g.spek.label}'),
        findsOneWidget,
        reason: 'gaya ${g.name} tidak menggambar isinya',
      );
    }
    C.pakai(gaya: Gaya.editorial);
  });

  testWidgets('setiap gaya x sudut ter-render tanpa exception', (tester) async {
    // Sudut mengubah jenis decoration itu sendiri: "miring" beralih dari
    // BoxDecoration ke ShapeDecoration, dan "pil" memakai radius raksasa yang
    // harus dibatasi tinggi. Kombinasinya diuji semua karena satu pasangan yang
    // gagal cuma tampil sebagai layar kosong di release.
    for (final g in Gaya.values) {
      for (final x in Sudut.values) {
        C.pakai(gaya: g, sudut: x);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            home: Latar(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(
                  child: Paper(
                    angkat: Angkat.tinggi,
                    pita: C.utama,
                    child: const Text('x'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 30));
        expect(
          tester.takeException(),
          isNull,
          reason: 'gaya ${g.name} + sudut ${x.name} melempar exception',
        );
      }
    }
    C.pakai(gaya: Gaya.editorial, sudut: Sudut.ikutGaya);
  });

  test('skala huruf menggerakkan SELURUH tangga tipografi', () {
    C.pakai(skalaHuruf: 1.0);
    final normal = [
      kDisplay,
      kJudul,
      kIsi,
      kRedup,
      kKutip,
      kFyiIsi,
    ].map((e) => e.fontSize!).toList();
    C.pakai(skalaHuruf: 1.3);
    final besar = [
      kDisplay,
      kJudul,
      kIsi,
      kRedup,
      kKutip,
      kFyiIsi,
    ].map((e) => e.fontSize!).toList();
    for (var i = 0; i < normal.length; i++) {
      // Kalau ada satu gaya huruf yang lupa dilewatkan uk(), ia akan diam di
      // ukuran lamanya dan hierarki tipografinya patah tanpa ada yang sadar.
      expect(
        besar[i],
        closeTo(normal[i] * 1.3, 0.01),
        reason: 'gaya huruf ke-$i tidak ikut skala',
      );
    }
    C.pakai(skalaHuruf: 1.0);
  });

  testWidgets('setiap pola latar ter-render tanpa exception', (tester) async {
    for (final p in PolaLatar.values) {
      LatarCfg.pola = p;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Latar(child: const SizedBox.expand()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.takeException(),
        isNull,
        reason: 'pola ${p.name} melempar exception',
      );
    }
    LatarCfg.pola = PolaLatar.gradien;
  });

  testWidgets('ganti pola latar TIDAK membongkar isi yang dibungkusnya', (
    tester,
  ) async {
    // Ini invarian yang dilanggar oleh bug "tekan latar, terlempar ke halaman
    // pertama". Latar dulu mengembalikan `Container(child:)` untuk pola polos
    // dan gradien, tapi `Stack([..., child])` untuk pola bergambar — jadi
    // KEDALAMAN child berpindah saat pola diganti menyeberangi kedua bentuk itu.
    // Flutter tak bisa mencocokkan elemen yang pindah tempat: ia membongkar
    // seluruh cabang lalu membangunnya dari nol, dan State di dalamnya lenyap.
    //
    // SEMUA pasangan diuji, bukan cuma satu, karena gejalanya dulu justru
    // membingungkan sebab hanya sebagian pasangan yang melompat.
    for (final dari in PolaLatar.values) {
      for (final ke in PolaLatar.values) {
        if (dari == ke) continue;

        // Dibongkar SENGAJA dulu supaya tiap pasangan mulai dari nol. Tanpa ini
        // penanda malah bertahan lintas iterasi — yang justru menandakan
        // perbaikannya bekerja, tapi membuat angka yang diperiksa menumpuk.
        await tester.pumpWidget(const SizedBox.shrink());

        LatarCfg.pola = dari;
        await tester.pumpWidget(
          MaterialApp(home: Latar(child: const _Penanda())),
        );
        await tester.pump(const Duration(milliseconds: 20));

        // Nilai ini hanya hidup di State. Kalau cabangnya dibongkar, ia nol lagi.
        await tester.tap(find.byType(_Penanda));
        await tester.pump(const Duration(milliseconds: 20));
        expect(
          find.text('nilai 1'),
          findsOneWidget,
          reason: 'penanda tidak bisa dinaikkan di pola ${dari.name}',
        );

        // Persis yang terjadi saat user menyentuh pola di Personalitas: nilainya
        // diubah, lalu seluruh aplikasi dibangun ulang dari akar.
        LatarCfg.pola = ke;
        await tester.pumpWidget(
          MaterialApp(home: Latar(child: const _Penanda())),
        );
        await tester.pump(const Duration(milliseconds: 20));

        expect(
          find.text('nilai 1'),
          findsOneWidget,
          reason: 'pindah pola ${dari.name} → ${ke.name} membongkar isinya',
        );
      }
    }
    LatarCfg.pola = PolaLatar.gradien;
  });




  test('state bawaan KOSONG — tak ada contoh yang harus dihapus dulu', () {
    final s = Store.bawaan();
    expect(s.blockAktif, isEmpty);
    expect(s.todoAktif, isEmpty);
  });

  test('personalisasi bolak-balik lewat JSON tanpa kehilangan apa pun', () {
    Personal.gaya = Gaya.brutalism;
    Personal.aksen = Aksen.ungu;
    Personal.kepadatan = Kepadatan.lega;
    Personal.skalaHuruf = 1.2;
    LatarCfg.pola = PolaLatar.topografi;
    LatarCfg.detikGanti = 300;

    final j = Personal.toJson();
    Personal.fromJson({});
    expect(
      Personal.gaya,
      Gaya.editorial,
      reason: 'bawaan tak dipakai saat kosong',
    );

    Personal.fromJson(j);
    expect(Personal.gaya, Gaya.brutalism);
    expect(Personal.aksen, Aksen.ungu);
    expect(Personal.kepadatan, Kepadatan.lega);
    expect(Personal.skalaHuruf, 1.2);
    expect(LatarCfg.pola, PolaLatar.topografi);
    expect(LatarCfg.detikGanti, 300);

    // Nilai asing tak boleh menjatuhkan seluruh personalisasi.
    Personal.fromJson({'gaya': 'gaya-yang-tak-pernah-ada', 'aksen': 'biru'});
    expect(Personal.gaya, Gaya.editorial);
    expect(Personal.aksen, Aksen.biru);

    Personal.fromJson({});
  });

  test('kunci widget dari berkas lama dibaca tanpa melempar dan tak ditulis '
      'lagi', () {
    addTearDown(() => Personal.fromJson({}));
    Personal.fromJson({
      'widgetMode': 'block',
      'widgetBlockId': 'x',
      'widgetLatar': '/lama/latar.jpg',
      'widgetRedup': 70,
      'aksen': 'ungu',
    });
    expect(Personal.aksen, Aksen.ungu, reason: 'kunci lain ikut hilang');
    final j = Personal.toJson();
    for (final k in [
      'widgetMode',
      'widgetBlockId',
      'widgetLatar',
      'widgetRedup',
    ]) {
      expect(j.containsKey(k), isFalse, reason: 'kunci lama "$k" ditulis lagi');
    }
  });











  test('pool tips lengkap dan tak ada yang kembar', () {
    // 115 sampai 7.6.1. 8.0.0 (aplikasi tinggal Catatan) membuang tips
    // Workspace, Koleksi, Sholat, Personalitas, dan pengingat, menulis ulang
    // satu tips cadangan, dan menyisakan 38. 9.4.2 menambah tips halaman web: 50.
    // 9.5.0 menambah satu tips Linimasa: 51.
    expect(Tips.jumlah, 51, reason: 'jumlah tips berubah tanpa disengaja');
    expect(
      Tips.semua.toSet().length,
      Tips.jumlah,
      reason: 'ada tips yang kembar',
    );
    for (final t in Tips.semua) {
      expect(t.trim(), isNotEmpty);
    }

    // Tiap golongan harus punya isi. Layar pembuka memilih GOLONGAN dulu baru
    // isinya; golongan kosong berarti pembagi nol, dan aplikasi gagal dibuka
    // sama sekali.
    for (final g in [
      Tips.penggunaan,
      Tips.web,
      Tips.harian,
      Tips.keamanan,
      Tips.cadangan,
      Tips.santai,
    ]) {
      expect(g, isNotEmpty);
    }
  });

  test('keterangan nama aplikasi tetap: itu arti Personal Daily Record', () {
    for (final p in ['lib/screens/pembuka.dart', 'lib/shell.dart']) {
      expect(File(p).readAsStringSync(), contains("'Catatan harian pribadi'"), reason: p);
    }
  });

  test('tips tak menjanjikan perilaku yang sudah berubah', () {
    // Tips itu MILIK APLIKASI, bukan milik pemakainya — isinya menjelaskan
    // aplikasi ini sendiri, jadi ia basi begitu perilakunya berubah. Yang ini
    // pernah terjadi sungguhan: aturan To Do dibalik pada 3.4.x, tugas yang
    // tak selesai kembali ke pool, tapi tipsnya masih menjanjikan sebaliknya
    // selama beberapa rilis.
    for (final t in Tips.semua) {
      expect(
        t.contains('tetap tinggal di meja'),
        isFalse,
        reason: 'tips ini menjanjikan perilaku To Do yang sudah dibalik: $t',
      );
      expect(
        t.contains('Jangan menghapus file data secara manual'),
        isFalse,
        reason: 'folder blok Catatan sekarang MEMANG boleh diatur sendiri',
      );
    }
  });







  group('rekaman suara', () {
    test('nama berkas = cap waktu saja, dan aman di FAT32', () {
      // Nama bloknya sudah jadi nama foldernya; mengulanginya di tiap berkas
      // cuma memanjangkan nama tanpa menambah informasi.
      final n = Rekam.capWaktu(DateTime(2026, 8, 23, 9, 5, 7));
      expect(n, '2026-08-23 09.05.07');
      // Titik, bukan titik dua: ':' dilarang di FAT32/exFAT — format kartu SD
      // dan penyimpanan bersama Android. Kegagalannya muncul sebagai rekaman
      // yang tak bisa DIBUAT, bukan sebagai nama yang dirapikan sendiri.
      expect(n.contains(':'), isFalse);
    });

    test('karakter terlarang dibuang dari nama blok', () {
      expect(Rekam.bersih('Fisika/Dasar: Bab 1'), 'Fisika Dasar Bab 1');
      expect(Rekam.bersih('  Kimia   Organik  '), 'Kimia Organik');
      // Titik di ujung membuat Windows menolak foldernya saat cadangan
      // disalin ke komputer, dan namanya diam-diam berubah.
      expect(Rekam.bersih('Statistika...'), 'Statistika');
      expect(Rekam.bersih('   '), 'Tanpa nama');
      expect(Rekam.bersih('///'), 'Tanpa nama');
    });

    test('spasi & huruf besar DIPERTAHANKAN', () {
      // Folder ini dibuka manusia lewat file manager. "Kalkulus Lanjut" jauh
      // lebih berguna daripada "kalkulus_lanjut".
      expect(Rekam.bersih('Kalkulus Lanjut'), 'Kalkulus Lanjut');
    });

    test('durasi terbaca manusia, dan jam muncul hanya kalau perlu', () {
      expect(Rekaman(nama: 'a', berkas: 'b', durasiMs: 424000).durasi, '7:04');
      expect(
        Rekaman(nama: 'a', berkas: 'b', durasiMs: 4360000).durasi,
        '1:12:40',
      );
      expect(Rekaman(nama: 'a', berkas: 'b', durasiMs: 0).durasi, '0:00');
    });

    test('rekaman selamat bolak-balik lewat JSON', () {
      final r = Rekaman(
        nama: 'Kalkulus - 2026-08-23 09.05.07',
        berkas: '/x/y/Kalkulus/z.m4a',
        durasiMs: 90000,
      );
      final b = Rekaman.fromJson(r.toJson());
      expect(b.nama, r.nama);
      expect(b.berkas, r.berkas);
      expect(b.durasiMs, 90000);
      expect(b.id, r.id);
    });

    test('rekaman menempel pada BLOK-nya, ikut tersimpan di AppState', () {
      final s = Store.bawaan();
      final c = Catatan(judul: 'Kalkulus')
        ..rekaman.add(Rekaman(nama: 'a', berkas: '/p/a.m4a', durasiMs: 10));
      s.catatan.add(c);

      final b = AppState.fromJson(s.toJson());
      expect(b.catatan.single.judul, 'Kalkulus');
      expect(b.catatan.single.rekaman.single.berkas, '/p/a.m4a');
    });

    test('blok berisi rekaman TIDAK dianggap kosong', () {
      // Merekam kuliah dulu lalu menulis catatannya belakangan (atau tak sama
      // sekali) itu wajar. Tanpa syarat ini, blok begitu terhapus sendiri
      // sebagai "kosong" beserta seluruh rekamannya.
      final c = Catatan();
      expect(c.kosong, isTrue);

      c.rekaman.add(Rekaman(nama: 'a', berkas: '/p/a.m4a'));
      expect(
        c.kosong,
        isFalse,
        reason:
            'blok yang cuma berisi rekaman dianggap kosong — '
            'rekamannya akan terhapus tanpa peringatan',
      );
    });

    test('catatan versi lama tanpa kunci rekaman tetap terbaca', () {
      final c = Catatan.fromJson({'judul': 'Lama', 'isi': 'x'});
      expect(c.rekaman, isEmpty);
      expect(c.judul, 'Lama');
    });

    test('folder dipisah per blok', () async {
      final a = await Store.folderCatatan('Kalkulus Lanjut');
      final b = await Store.folderCatatan('Fisika Dasar');
      expect(a, isNot(b));
      expect(
        a.endsWith('/Data/Catatan/Kalkulus Lanjut'),
        isTrue,
        reason: 'folder tak dinamai sesuai bloknya — salinan jadi tercampur',
      );
    });
  });


  group('bank foto per blok', () {
    test('foto menempel pada BLOK-nya, ikut tersimpan', () {
      final s = Store.bawaan();
      s.catatan.add(
        Catatan(judul: 'Kalkulus')
          ..foto.add(
            Foto(
              nama: 'Kalkulus - 2026-08-23 09.05.07',
              berkas: '/p/Kalkulus/x.jpg',
              keterangan: 'papan tulis bab 3',
            ),
          ),
      );

      final b = AppState.fromJson(s.toJson());
      final f = b.catatan.single.foto.single;
      expect(f.berkas, '/p/Kalkulus/x.jpg');
      expect(f.keterangan, 'papan tulis bab 3');
      expect(f.nama, 'Kalkulus - 2026-08-23 09.05.07');
    });

    test('keterangan kosong tak ikut ditulis ke berkas', () {
      // Memaksa memberi judul tiap jepretan membuat orang berhenti memotret,
      // jadi keterangan memang boleh kosong — dan kunci kosong di berkas cuma
      // menambah berat tanpa arti.
      final f = Foto(nama: 'a', berkas: '/p/a.jpg');
      expect(f.toJson().containsKey('keterangan'), isFalse);
      expect(Foto.fromJson(f.toJson()).keterangan, '');
    });

    test('blok berisi FOTO saja tidak dianggap kosong', () {
      // Kalau dianggap kosong, blok itu terhapus sendiri saat editornya
      // ditutup — beserta seluruh fotonya.
      final c = Catatan();
      expect(c.kosong, isTrue);
      c.foto.add(Foto(nama: 'a', berkas: '/p/a.jpg'));
      expect(
        c.kosong,
        isFalse,
        reason: 'blok yang cuma berisi foto dianggap kosong',
      );
    });

    test('catatan versi lama tanpa kunci foto tetap terbaca', () {
      final c = Catatan.fromJson({'judul': 'Lama', 'isi': 'x'});
      expect(c.foto, isEmpty);
      expect(c.rekaman, isEmpty);
    });

    test('SATU folder per blok — suara, foto, dan teks bersama', () async {
      // Seluruh gunanya susunan ini: satu blok = satu folder yang tinggal
      // disalin ke mana pun dalam satu gerakan, tanpa perlu tahu apa pun
      // tentang aplikasi ini. Sampai 3.5.1 isinya terpecah dua dan mengambil
      // satu topik keluar berarti mengunjungi dua tempat.
      final a = await Store.folderCatatan('Kalkulus Lanjut');
      final b = await Store.folderCatatan('Fisika Dasar');

      expect(a, isNot(b), reason: 'dua blok masuk folder yang sama');
      expect(
        a.endsWith('/Data/Catatan/Kalkulus Lanjut'),
        isTrue,
        reason: 'folder blok tak dinamai persis seperti bloknya',
      );
    });

    test('nama blok yang mengandung karakter terlarang tetap aman', () async {
      // Nama folder disusun dari nama blok apa adanya; '/' di dalamnya akan
      // membuat folder bersarang yang tak pernah diniatkan.
      final f = await Store.folderCatatan('Fisika/Dasar: Bab 1');
      expect(f.endsWith('/Data/Catatan/Fisika Dasar Bab 1'), isTrue);
    });

    testWidgets('kartu blok menampilkan tombol Foto dan Dari galeri', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s = Store.bawaan();
      s.catatan.add(Catatan(judul: 'Kalkulus'));

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: CatatanScreen(state: s),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Rekam suara'), findsOneWidget);
      expect(find.text('Foto'), findsOneWidget);
      expect(find.text('Dari galeri'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('berkas foto yang hilang tak menumbangkan daftar', (
      tester,
    ) async {
      // Berkas bisa dihapus dari luar aplikasi (file manager, pembersih
      // penyimpanan). Yang benar adalah petak bertanda, bukan seluruh halaman
      // yang gagal digambar.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s = Store.bawaan();
      s.catatan.add(
        Catatan(judul: 'Kalkulus')
          ..foto.add(Foto(nama: 'hilang', berkas: '/tak/ada/x.jpg')),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: CatatanScreen(state: s),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('1 foto'), findsOneWidget);
      await tester.tap(find.text('1 foto'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        tester.takeException(),
        isNull,
        reason: 'berkas foto yang hilang menumbangkan kartu blok',
      );
    });
  });

  group('satu folder per blok', () {
    test('catatan.txt ditulis, dan judulnya ikut di puncak', () async {
      // Berkas ini ada supaya bisa dibaca SIAPA PUN di mana pun — editor apa
      // pun, tanpa aplikasi ini. Judul disertakan karena ia akan dibaca di
      // tempat yang tak punya konteks folder, misalnya sesudah disalin
      // sendirian.
      final c = Catatan(judul: 'Kalkulus', isi: 'turunan parsial\nbab 3');
      await Store.tulisCatatanTxt(c);

      final f = File('${await Store.folderCatatan('Kalkulus')}/catatan.txt');
      expect(await f.exists(), isTrue, reason: 'catatan.txt tak ditulis');
      final isi = await f.readAsString();
      expect(isi.startsWith('Kalkulus'), isTrue);
      expect(isi.contains('turunan parsial'), isTrue);
      expect(isi.contains('bab 3'), isTrue);
    });

    test('catatan yang dikosongkan MENGHAPUS berkasnya', () async {
      // Folder yang penuh berkas 0 byte terbaca sebagai berantakan.
      final c = Catatan(judul: 'Fisika', isi: 'ada isinya');
      await Store.tulisCatatanTxt(c);
      final f = File('${await Store.folderCatatan('Fisika')}/catatan.txt');
      expect(await f.exists(), isTrue);

      c.isi = '   ';
      await Store.tulisCatatanTxt(c);
      expect(
        await f.exists(),
        isFalse,
        reason: 'berkas kosong disisakan, bukan dihapus',
      );
    });

    test('isi folder blok DATAR — tak ada folder di dalam folder', () async {
      // Ini yang membuat susunannya berguna: buka satu folder, semua isinya
      // langsung terlihat, tinggal disalin. Begitu ada subfolder, "salin satu
      // topik" berubah jadi "telusuri dulu isinya" — persis masalah yang
      // susunan ini datang untuk menyelesaikannya.
      final c = Catatan(judul: 'Kalkulus Lanjut', isi: 'turunan parsial');
      final folder = await Store.folderCatatan(c.tajuk);
      Directory(folder).createSync(recursive: true);

      // Keempat jenis isi, lewat jalur yang sama dengan yang dipakai aplikasi.
      await Store.tulisCatatanTxt(c);
      File(
        '$folder/${Rekam.capWaktu(DateTime(2026, 8, 24, 9, 5, 7))}.m4a',
      ).writeAsStringSync('audio');
      File(
        '$folder/${Rekam.capWaktu(DateTime(2026, 8, 24, 9, 41, 22))}.jpg',
      ).writeAsStringSync('gambar');
      File('$folder/Materi 3.pdf').writeAsStringSync('pdf');

      final isi = Directory(folder).listSync();
      expect(
        isi.whereType<Directory>(),
        isEmpty,
        reason: 'ada folder di dalam folder blok',
      );
      expect(
        isi.length,
        4,
        reason: 'jumlah berkas tak sesuai — ada yang tak tertulis',
      );
      // Nama berkas diambil lewat uri.pathSegments, bukan memotong jalur
      // sendiri: folderCatatan menyusun jalurnya dengan '/' sedangkan Windows
      // mengembalikannya dengan '', dan memotong dengan satu pemisah saja
      // menyisakan nama folder menempel di depan nama berkasnya.
      expect(isi.map((e) => e.uri.pathSegments.last).toSet(), {
        'catatan.txt',
        '2026-08-24 09.05.07.m4a',
        '2026-08-24 09.41.22.jpg',
        'Materi 3.pdf',
      });
    });

    test('audio dan foto masuk folder yang SAMA', () async {
      final folder = await Store.folderCatatan('Kimia Organik');
      final nama = Rekam.capWaktu(DateTime(2026, 8, 23, 9, 5, 7));
      expect(
        '$folder/$nama.m4a'.contains('/Data/Catatan/Kimia Organik/'),
        isTrue,
      );
      expect(
        '$folder/$nama.jpg'.contains('/Data/Catatan/Kimia Organik/'),
        isTrue,
      );
    });

    group('migrasi dari susunan lama', () {
      /// Buat berkas palsu di susunan LAMA, seperti hasil versi <= 3.5.1.
      Future<AppState> siapkanLama() async {
        final akar = await Store.lokasiData();
        final rek = Directory('$akar/Rekaman/Kalkulus')
          ..createSync(recursive: true);
        final fot = Directory('$akar/Foto/Kalkulus')
          ..createSync(recursive: true);
        File(
          '${rek.path}/Kalkulus - 2026-08-22 10.00.00.m4a',
        ).writeAsStringSync('audio');
        File(
          '${fot.path}/Kalkulus - 2026-08-22 10.05.00.jpg',
        ).writeAsStringSync('gambar');

        final s = Store.bawaan();
        s.catatan.add(
          Catatan(judul: 'Kalkulus', isi: 'catatan lama')
            ..rekaman.add(
              Rekaman(
                nama: 'Kalkulus - 2026-08-22 10.00.00',
                berkas: '${rek.path}/Kalkulus - 2026-08-22 10.00.00.m4a',
                durasiMs: 1000,
              ),
            )
            ..foto.add(
              Foto(
                nama: 'Kalkulus - 2026-08-22 10.05.00',
                berkas: '${fot.path}/Kalkulus - 2026-08-22 10.05.00.jpg',
              ),
            ),
        );
        return s;
      }

      test('berkas dipindah DAN jalurnya diperbarui', () async {
        // Kalau berkasnya pindah tapi jalurnya tidak, hasilnya bentuk
        // kehilangan data yang paling menjengkelkan: berkasnya utuh di disk,
        // cuma tak bisa ditemukan lagi oleh aplikasinya.
        final s = await siapkanLama();
        expect(await Store.migrasiFolderCatatan(s), isTrue);

        final tujuan = await Store.folderCatatan('Kalkulus');
        final r = s.catatan.single.rekaman.single;
        final f = s.catatan.single.foto.single;

        expect(
          r.berkas.startsWith(tujuan),
          isTrue,
          reason: 'jalur rekaman tak diperbarui',
        );
        expect(
          f.berkas.startsWith(tujuan),
          isTrue,
          reason: 'jalur foto tak diperbarui',
        );
        expect(
          File(r.berkas).existsSync(),
          isTrue,
          reason: 'berkas rekaman tak ada di tempat barunya',
        );
        expect(
          File(f.berkas).existsSync(),
          isTrue,
          reason: 'berkas foto tak ada di tempat barunya',
        );
        expect(
          File(r.berkas).readAsStringSync(),
          'audio',
          reason: 'isi berkas berubah saat dipindah',
        );
      });

      test('catatan.txt ikut dibuat saat migrasi', () async {
        final s = await siapkanLama();
        await Store.migrasiFolderCatatan(s);
        final f = File('${await Store.folderCatatan('Kalkulus')}/catatan.txt');
        expect(await f.exists(), isTrue);
        expect(await f.readAsString(), contains('catatan lama'));
      });

      test('dijalankan dua kali tak merusak apa pun', () async {
        // Migrasi berjalan tiap aplikasi dibuka. Yang kedua dan seterusnya
        // harus jadi bukan-operasi, bukan memindahkan berkas yang sudah pindah.
        final s = await siapkanLama();
        await Store.migrasiFolderCatatan(s);
        final jalur = s.catatan.single.rekaman.single.berkas;

        expect(
          await Store.migrasiFolderCatatan(s),
          isFalse,
          reason: 'migrasi kedua mengaku memindahkan sesuatu',
        );
        expect(s.catatan.single.rekaman.single.berkas, jalur);
        expect(File(jalur).existsSync(), isTrue);
      });

      test('state tanpa berkas lama tak melaporkan perubahan', () async {
        final s = Store.bawaan()..catatan.add(Catatan(judul: 'Baru', isi: 'x'));
        expect(await Store.migrasiFolderCatatan(s), isFalse);
      });

      test(
        'berkas yang sudah hilang dari disk dilewati, bukan melempar',
        () async {
          final akar = await Store.lokasiData();
          final s = Store.bawaan();
          s.catatan.add(
            Catatan(judul: 'Hantu')
              ..rekaman.add(
                Rekaman(
                  nama: 'x',
                  berkas: '$akar/Rekaman/Hantu/tak-pernah-ada.m4a',
                ),
              ),
          );

          expect(await Store.migrasiFolderCatatan(s), isFalse);
          expect(
            s.catatan.single.rekaman.single.berkas.contains('/Rekaman/'),
            isTrue,
            reason: 'jalur diubah padahal berkasnya tak pernah dipindah',
          );
        },
      );
    });
  });

  group('ganti nama blok Catatan', () {
    /// Siapkan satu blok berisi rekaman DAN foto di folder yang sungguhan.
    Future<(AppState, Catatan)> siapkan() async {
      final folder = await Store.folderCatatan('Kalkulus');
      Directory(folder).createSync(recursive: true);
      File('$folder/2026-08-23 09.05.07.m4a').writeAsStringSync('audio');
      File('$folder/2026-08-23 09.41.22.jpg').writeAsStringSync('gambar');

      final c = Catatan(judul: 'Kalkulus', isi: 'turunan parsial')
        ..rekaman.add(
          Rekaman(
            nama: '2026-08-23 09.05.07',
            berkas: '$folder/2026-08-23 09.05.07.m4a',
            durasiMs: 1000,
          ),
        )
        ..foto.add(
          Foto(
            nama: '2026-08-23 09.41.22',
            berkas: '$folder/2026-08-23 09.41.22.jpg',
          ),
        );
      await Store.tulisCatatanTxt(c);

      final s = Store.bawaan()..catatan.add(c);
      return (s, c);
    }

    testWidgets('folder ikut pindah, dan jalur audio DAN foto diperbarui', (
      tester,
    ) async {
      // Ini jalur yang paling gampang setengah jadi: memindahkan folder itu
      // mudah diingat, memperbarui jalur foto sesudahnya tidak — dan
      // akibatnya foto "hilang" padahal berkasnya utuh di folder baru.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late AppState s;
      late Catatan c;
      await tester.runAsync(() async {
        final r = await siapkan();
        s = r.$1;
        c = r.$2;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: CatatanScreen(state: s),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // SELURUH rantai ganti-nama dijalankan di dalam runAsync.
      //
      // Kalau tapnya di luar, `_ganti` lahir di zona fake-async dan seluruh
      // I/O berkas sesudahnya menggantung selamanya — ujinya lalu melaporkan
      // "jalur tak diperbarui", padahal yang terjadi kodenya tak pernah
      // sampai ke sana. Yang harus berada di zona nyata adalah PEMBUATNYA.
      await tester.runAsync(() async {
        await tester.tap(find.text('Kalkulus'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          find.text('Nama blok'),
          findsOneWidget,
          reason: 'menekan judul tak membuka dialog ganti nama',
        );

        await tester.enterText(find.byType(TextField).last, 'Kalkulus Lanjut');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.widgetWithText(TextButton, 'Simpan'));
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump(const Duration(milliseconds: 300));

      expect(c.judul, 'Kalkulus Lanjut');

      final baru = await Store.folderCatatan('Kalkulus Lanjut');
      expect(
        c.rekaman.single.berkas.startsWith(baru),
        isTrue,
        reason: 'jalur rekaman masih menunjuk folder lama',
      );
      expect(
        c.foto.single.berkas.startsWith(baru),
        isTrue,
        reason: 'jalur FOTO masih menunjuk folder lama',
      );
      expect(
        File(c.rekaman.single.berkas).existsSync(),
        isTrue,
        reason: 'berkas rekaman tak ada di folder baru',
      );
      expect(
        File(c.foto.single.berkas).existsSync(),
        isTrue,
        reason: 'berkas foto tak ada di folder baru',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('catatan.txt ikut ke folder baru, tak tertinggal di lama', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late AppState s;
      await tester.runAsync(() async {
        s = (await siapkan()).$1;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: CatatanScreen(state: s),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      await tester.runAsync(() async {
        await tester.tap(find.text('Kalkulus'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.enterText(find.byType(TextField).last, 'Kalkulus Lanjut');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.widgetWithText(TextButton, 'Simpan'));
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump(const Duration(milliseconds: 300));

      final baru = File(
        '${await Store.folderCatatan('Kalkulus Lanjut')}/catatan.txt',
      );
      expect(
        baru.existsSync(),
        isTrue,
        reason: 'catatan.txt tak ikut ke folder baru',
      );
      expect(baru.readAsStringSync(), contains('turunan parsial'));
      // Folder lama tak boleh menyisakan salinan yang akan membingungkan saat
      // dibuka lewat file manager.
      expect(
        Directory(await Store.folderCatatan('Kalkulus')).existsSync(),
        isFalse,
        reason: 'folder lama masih ada — isinya jadi kembar di disk',
      );
    });
  });

  group('lampiran dokumen di blok Catatan', () {
    test('ekstensi DIPERTAHANKAN di nama, beda dari rekaman & foto', () {
      // Di sini ekstensi justru informasi utamanya: .pdf dan .pptx memberi
      // tahu apa yang akan terjadi kalau ditekan.
      final l = Lampiran(nama: 'Materi 3.pdf', berkas: '/p/x.pdf', ukuran: 900);
      expect(l.nama.endsWith('.pdf'), isTrue);
      expect(l.jenis, 'pdf');
      expect(Lampiran(nama: 'TUGAS.DOCX', berkas: '/p/y').jenis, 'docx');
      expect(Lampiran(nama: 'tanpaekstensi', berkas: '/p/z').jenis, '');
    });

    test('selamat bolak-balik lewat JSON, beserta ukurannya', () {
      final c = Catatan(judul: 'Ekonometrika')
        ..lampiran.add(
          Lampiran(
            nama: 'Slide 2.pptx',
            berkas: '/p/Ekonometrika/Slide 2.pptx',
            ukuran: 5242880,
          ),
        );
      final b = Catatan.fromJson(c.toJson());
      final l = b.lampiran.single;
      expect(l.nama, 'Slide 2.pptx');
      expect(l.berkas, '/p/Ekonometrika/Slide 2.pptx');
      expect(l.ukuran, 5242880);
    });

    test('blok berisi LAMPIRAN saja tidak dianggap kosong', () {
      // Kalau dianggap kosong, blok itu terhapus sendiri saat editornya
      // ditutup — beserta berkas dari dosen yang barusan disimpan.
      final c = Catatan();
      expect(c.kosong, isTrue);
      c.lampiran.add(Lampiran(nama: 'a.pdf', berkas: '/p/a.pdf'));
      expect(
        c.kosong,
        isFalse,
        reason: 'blok yang cuma berisi lampiran dianggap kosong',
      );
    });

    test('catatan versi lama tanpa kunci lampiran tetap terbaca', () {
      final c = Catatan.fromJson({'judul': 'Lama', 'isi': 'x'});
      expect(c.lampiran, isEmpty);
    });

    test('ukuran terbaca manusia', () {
      expect(BerkasMasuk.ukuranTeks(512), '512 B');
      expect(BerkasMasuk.ukuranTeks(2048), '2 KB');
      expect(BerkasMasuk.ukuranTeks(5 * 1024 * 1024), '5.0 MB');
    });

    testWidgets('lampiran tampil di kartu blok tanpa perlu dibuka', (
      tester,
    ) async {
      // Sengaja tak dilipat seperti rekaman dan foto: yang dicari orang dari
      // lampiran adalah "mana berkas yang tadi dikirim dosen", dan pertanyaan
      // itu tak terjawab kalau daftarnya harus dibuka dulu.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s = Store.bawaan();
      s.catatan.add(
        Catatan(judul: 'Ekonometrika')
          ..lampiran.add(
            Lampiran(nama: 'Materi 3.pdf', berkas: '/p/a.pdf', ukuran: 1048576),
          ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: CatatanScreen(state: s),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Materi 3.pdf'), findsOneWidget);
      expect(find.text('1.0 MB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('layar simpan menawarkan blok yang ada DAN blok baru', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s = Store.bawaan();
      s.catatan.add(Catatan(judul: 'Ekonometrika'));
      s.catatan.add(Catatan(judul: 'Kewirausahaan'));

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: SimpanDokumenScreen(
            state: s,
            nama: 'Materi 3.pdf',
            ukuran: 1048576,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Materi 3.pdf'), findsOneWidget);
      expect(find.text('1.0 MB'), findsOneWidget);
      expect(find.text('Ekonometrika'), findsOneWidget);
      expect(find.text('Kewirausahaan'), findsOneWidget);
      expect(
        find.text('Blok baru'),
        findsOneWidget,
        reason: 'tak ada jalan menyimpan ke blok yang belum ada',
      );

      // Tombolnya dipaku di bawah — harus terjangkau tanpa menggulir.
      expect(find.widgetWithText(Tombol, 'Simpan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nama blok baru ditebak dari nama berkasnya', (tester) async {
      // Tebakan yang jelas salahnya dan gampang diganti lebih baik daripada
      // "Blok 7" yang tak memberi petunjuk apa pun tentang isinya.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s = Store.bawaan();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: SimpanDokumenScreen(
            state: s,
            nama: 'EKONOMETRIKA Pertemuan 2.pdf',
            ukuran: 100,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Tanpa sisi native, penyimpanannya gagal dan blok tak boleh tertinggal
      // sebagai sampah di daftar.
      await tester.tap(find.widgetWithText(Tombol, 'Simpan'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        tester.takeException(),
        isNull,
        reason: 'kegagalan menyimpan menumbangkan layar',
      );
      // Blok baru TAK BOLEH tertinggal kalau berkasnya gagal disalin. Karena
      // namanya mirip nama berkas, blok sampah begitu terbaca seolah berhasil.
      expect(
        s.catatan,
        isEmpty,
        reason: 'blok kosong tertinggal padahal penyimpanan gagal',
      );
    });
  });

  group('rekaman terputus diselamatkan', () {
    /// Buat blok + berkas rekaman yang "sedang berjalan", lalu penandanya.
    Future<(AppState, String)> siapkan({int ukuran = 3 * 1024 * 1024}) async {
      final c = Catatan(judul: 'Ekonometrika');
      final s = Store.bawaan()..catatan.add(c);
      final folder = await Store.folderCatatan(c.tajuk);
      Directory(folder).createSync(recursive: true);
      final jalur = '$folder/2026-08-24 09.00.00.m4a';
      File(jalur).writeAsBytesSync(List.filled(ukuran, 0));
      await Store.tandaiRekamJalan(
        blokId: c.id,
        jalur: jalur,
        mulaiMs: DateTime.now().millisecondsSinceEpoch,
      );
      return (s, jalur);
    }

    test('berkas panjang yang terputus DIDAFTARKAN ke bloknya', () async {
      // Inilah bug yang menghancurkan rekaman 30 menit: prosesnya dibunuh,
      // berhenti() tak pernah dipanggil, entri rekamannya tak pernah dibuat —
      // dan berkas berisi puluhan menit kuliah tergeletak tanpa satu pun yang
      // menunjuknya. Dari sisi pemakainya, itu sama saja dengan hilang.
      final (s, jalur) = await siapkan();
      expect(s.catatan.single.rekaman, isEmpty);

      final blok = await Store.pulihkanRekaman(s);

      expect(blok, 'Ekonometrika');
      expect(
        s.catatan.single.rekaman.single.berkas,
        jalur,
        reason: 'rekaman terputus tak didaftarkan ke bloknya',
      );
      expect(
        File(jalur).existsSync(),
        isTrue,
        reason: 'berkasnya ikut terhapus — justru itu yang dijaga',
      );
    });

    test('durasinya DIPERKIRAKAN dari ukuran berkas', () async {
      // 96 kbps mono = 12.000 byte/detik. Perkiraan yang meleset beberapa
      // detik jauh lebih baik daripada rekaman yang tak terdaftar sama sekali.
      final (s, _) = await siapkan(ukuran: 12000 * 60); // ≈ 60 detik
      await Store.pulihkanRekaman(s);
      final ms = s.catatan.single.rekaman.single.durasiMs;
      expect(ms, greaterThan(55000));
      expect(ms, lessThan(65000));
    });

    test('berkas kependekan dibuang, tak jadi entri kosong', () async {
      final (s, jalur) = await siapkan(ukuran: 1024);
      expect(await Store.pulihkanRekaman(s), isNull);
      expect(s.catatan.single.rekaman, isEmpty);
      expect(File(jalur).existsSync(), isFalse);
    });

    test('penanda DIHAPUS sesudah dipulihkan — tak berulang', () async {
      // Kalau penandanya tinggal, rekaman yang sama akan didaftarkan lagi tiap
      // aplikasi dibuka, dan daftarnya penuh entri kembar.
      final (s, _) = await siapkan();
      expect(await Store.pulihkanRekaman(s), 'Ekonometrika');
      expect(
        await Store.pulihkanRekaman(s),
        isNull,
        reason: 'penanda tak dihapus — pemulihan berulang',
      );
      expect(s.catatan.single.rekaman.length, 1);
    });

    test('yang sudah terdaftar tak digandakan', () async {
      final (s, jalur) = await siapkan();
      s.catatan.single.rekaman.add(
        Rekaman(nama: 'sudah', berkas: jalur, durasiMs: 1000),
      );
      expect(await Store.pulihkanRekaman(s), isNull);
      expect(s.catatan.single.rekaman.length, 1);
    });

    test('berhenti normal MENGHAPUS penandanya', () async {
      final (s, _) = await siapkan();
      await Store.hapusTandaRekam();
      expect(
        await Store.pulihkanRekaman(s),
        isNull,
        reason: 'penanda tak terhapus saat rekaman berakhir normal',
      );
    });

    test('tanpa penanda sama sekali: diam, bukan melempar', () async {
      final s = Store.bawaan();
      expect(await Store.pulihkanRekaman(s), isNull);
    });

    test('blok yang sudah dihapus: dilewati, bukan melempar', () async {
      final (s, _) = await siapkan();
      s.catatan.clear();
      expect(await Store.pulihkanRekaman(s), isNull);
    });

    test('berkasnya hilang dari disk: dilewati', () async {
      final (s, jalur) = await siapkan();
      File(jalur).deleteSync();
      expect(await Store.pulihkanRekaman(s), isNull);
      expect(s.catatan.single.rekaman, isEmpty);
    });
  });

  group('sapu berkas yatim', () {
    Future<(AppState, String)> siapkan() async {
      final c = Catatan(judul: 'Ekonometrika', isi: 'x');
      final s = Store.bawaan()..catatan.add(c);
      final folder = await Store.folderCatatan(c.tajuk);
      Directory(folder).createSync(recursive: true);
      return (s, folder);
    }

    test(
      'audio, foto, dan dokumen yang belum dikenal ikut terdaftar',
      () async {
        // Susunan satu-folder-per-blok memang dibuat supaya bisa dibuka dan
        // disalin manusia. Kalau aplikasi lalu mengabaikan apa yang ditaruh di
        // sana, susunannya cuma setengah jujur.
        final (s, folder) = await siapkan();
        File(
          '$folder/2026-08-24 09.00.00.m4a',
        ).writeAsBytesSync(List.filled(12000 * 30, 0));
        File('$folder/papan tulis.jpg').writeAsBytesSync(List.filled(5000, 0));
        File('$folder/Materi 3.pdf').writeAsBytesSync(List.filled(2000, 0));

        expect(await Store.sapuBerkasYatim(s), 3);

        final c = s.catatan.single;
        expect(c.rekaman.single.nama, '2026-08-24 09.00.00');
        expect(c.foto.single.nama, 'papan tulis');
        expect(
          c.lampiran.single.nama,
          'Materi 3.pdf',
          reason:
              'ekstensi dokumen harus utuh — ia yang memberi tahu '
              'apa yang terjadi kalau ditekan',
        );
        expect(c.lampiran.single.ukuran, 2000);
      },
    );

    test('durasi audio diperkirakan dari ukurannya', () async {
      final (s, folder) = await siapkan();
      File('$folder/a.m4a').writeAsBytesSync(List.filled(12000 * 45, 0));
      await Store.sapuBerkasYatim(s);
      final ms = s.catatan.single.rekaman.single.durasiMs;
      expect(ms, greaterThan(40000));
      expect(ms, lessThan(50000));
    });

    test('catatan.txt TIDAK ikut jadi lampiran', () async {
      // Ia berkas pendamping milik aplikasi, bukan isi yang dititipkan.
      final (s, _) = await siapkan();
      await Store.tulisCatatanTxt(s.catatan.single);
      expect(await Store.sapuBerkasYatim(s), 0);
      expect(s.catatan.single.lampiran, isEmpty);
    });

    test('yang SUDAH terdaftar tak digandakan', () async {
      final (s, folder) = await siapkan();
      final jalur = '$folder/a.m4a';
      File(jalur).writeAsBytesSync(List.filled(12000 * 10, 0));

      expect(await Store.sapuBerkasYatim(s), 1);
      expect(
        await Store.sapuBerkasYatim(s),
        0,
        reason: 'sapuan kedua mendaftarkan berkas yang sama lagi',
      );
      expect(s.catatan.single.rekaman.length, 1);
    });

    test('berkas 0 byte dilewati', () async {
      // Sisa jepretan kamera yang dibatalkan, atau berkas yang gagal disalin.
      final (s, folder) = await siapkan();
      File('$folder/kosong.jpg').writeAsBytesSync([]);
      expect(await Store.sapuBerkasYatim(s), 0);
      expect(s.catatan.single.foto, isEmpty);
    });

    test('blok tanpa folder dilewati, bukan melempar', () async {
      final s = Store.bawaan()..catatan.add(Catatan(judul: 'Belum pernah'));
      expect(await Store.sapuBerkasYatim(s), 0);
    });

    test('berkas milik blok lain tak tertukar', () async {
      final a = Catatan(judul: 'Ekonometrika');
      final b = Catatan(judul: 'Kewirausahaan');
      final s = Store.bawaan()..catatan.addAll([a, b]);
      final fa = await Store.folderCatatan(a.tajuk);
      final fb = await Store.folderCatatan(b.tajuk);
      Directory(fa).createSync(recursive: true);
      Directory(fb).createSync(recursive: true);
      File('$fa/satu.m4a').writeAsBytesSync(List.filled(20000, 0));
      File('$fb/dua.m4a').writeAsBytesSync(List.filled(20000, 0));

      await Store.sapuBerkasYatim(s);
      expect(a.rekaman.single.nama, 'satu');
      expect(b.rekaman.single.nama, 'dua');
    });
  });


  group('kunci aplikasi', () {
    test('yang tersimpan adalah SIDIK, bukan PIN-nya', () async {
      final s = Settings();
      expect(s.adaKunci, isFalse, reason: 'bawaan harus tanpa kunci');

      await Kunci.pasang(s, '2468');
      expect(s.adaKunci, isTrue);

      // Inti seluruh urusan pengadukan: angkanya tak boleh muncul di mana pun,
      // termasuk di berkas cadangan yang dikirim keluar HP.
      expect(
        jsonEncode(s.toJson()),
        isNot(contains('2468')),
        reason: 'PIN tergeletak sebagai angka di dalam state',
      );

      expect(Kunci.cocok('2468', s), isTrue);
      expect(Kunci.cocok('2467', s), isFalse);
      expect(Kunci.cocok('24680', s), isFalse);
      expect(Kunci.cocok('', s), isFalse);
    });

    test('garam baru tiap pemasangan — PIN sama, sidik berbeda', () async {
      final a = Settings();
      final b = Settings();
      await Kunci.pasang(a, '1379');
      await Kunci.pasang(b, '1379');
      expect(a.pinGaram, isNot(b.pinGaram));
      // Kalau dua PIN yang sama menghasilkan sidik yang sama, garamnya tidak
      // benar-benar ikut diaduk — dan satu tabel jawaban bisa membuka semua.
      expect(a.pinSidik, isNot(b.pinSidik));
    });

    test('kunci selamat bolak-balik lewat JSON', () async {
      final s = Settings();
      await Kunci.pasang(s, '135790');
      s.sidikJari = true;
      s.kunciSetelahDetik = 60;

      final pulih = Settings.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
      );
      expect(
        Kunci.cocok('135790', pulih),
        isTrue,
        reason: 'kunci hilang sesudah dimuat ulang — user terkunci keluar',
      );
      expect(pulih.sidikJari, isTrue);
      expect(pulih.kunciSetelahDetik, 60);
    });

    test('mencabut kunci membersihkan sidik DAN sidik jari', () async {
      final s = Settings();
      await Kunci.pasang(s, '9753');
      s.sidikJari = true;

      Kunci.lepas(s);
      expect(s.adaKunci, isFalse);
      expect(s.pinGaram, isEmpty);
      // Sidik jari tak pernah berdiri sendiri: membiarkannya menyala tanpa PIN
      // berarti sakelar yang menyala tapi tak menjaga apa pun.
      expect(s.sidikJari, isFalse);
    });
  });

  group('hitungan di dalam catatan', () {
    num? b(String s) => Hitung.bacaBaris(s);

    test('kata diabaikan, angka dijumlahkan', () {
      expect(b('belanja 25rb + bensin 30k'), 55000);
      expect(b('makan siang 18.500'), 18500);
      expect(b('1 juta - 250rb'), 750000);
    });

    test('empat operasi dan tanda kurung', () {
      expect(b('10 * 3'), 30);
      expect(b('(2+3)*4'), 20);
      expect(b('100 / 4'), 25);
      expect(b('2 + 3 * 4'), 14, reason: 'urutan operasi terbalik');
    });

    test('x dan : jadi kali/bagi HANYA kalau berdiri sendiri', () {
      expect(b('3 x 4'), 12);
      expect(b('100 : 4'), 25);
      // Kalau tidak, huruf di tengah kata ikut jadi operator dan seluruh
      // barisnya salah dibaca tanpa ada tanda apa pun bahwa itu terjadi.
      expect(b('box 5'), 5);
      expect(b('xl 12'), 12);
    });

    test('persen dibaca sebagai "sekian persen dari"', () {
      // Yang dimaksud orang saat menulis persen di catatan belanja, bukan sisa bagi.
      expect(b('50000 % 10'), 5000);
    });

    test('baris tanpa angka tidak menghasilkan apa-apa', () {
      expect(b('rapat sore nanti'), isNull);
      expect(b(''), isNull);
    });

    test('jawaban lama di kanan tanda sama-dengan tidak dipercaya', () {
      // Angka di kanan '=' bisa basi. Yang dibaca sisi kirinya.
      expect(b('20rb + 30rb = 40000'), 50000);
    });

    test('bagi nol tidak menghasilkan tak-hingga', () {
      expect(b('10 / 0'), isNull);
    });

    test('judul dan baris dalam kurung siku tidak masuk total', () {
      final h = Hitung.baca(
        '# Belanja Sabtu\n'
        'sayur 12rb\n'
        'ayam 38rb\n'
        '[bulan lalu 60rb]\n'
        'bukan angka sama sekali',
      );
      expect(
        h.total,
        50000,
        reason: 'judul atau baris kurung siku ikut terjumlah',
      );
      // Lima baris masuk daftar, tapi hanya tiga yang berangka.
      expect(h.baris.length, 5);
      expect(h.berangka.length, 3);
    });

    test('total menjumlah seluruh baris berangka', () {
      final h = Hitung.baca('kopi 25rb\nroti 15rb\n2 x 3000');
      expect(h.total, 46000);
      expect(h.adaHitungan, isTrue);
    });
  });

  group('parser uang', () {
    test('dengan satuan: koma/titik = desimal', () {
      expect(Money.parseOne('1,3 juta'), 1300000);
      expect(Money.parseOne('1.3 juta'), 1300000);
      expect(Money.parseOne('10K'), 10000);
      expect(Money.parseOne('9rb'), 9000);
    });

    test('tanpa satuan: koma/titik = pemisah ribuan', () {
      expect(Money.parseOne('23.500'), 23500);
      expect(Money.parseOne('100000'), 100000);
    });

    test('satu baris jadi beberapa transaksi', () {
      expect(Money.parseList('10K + 23.500 + 1 juta'), [10000, 23500, 1000000]);
    });

    test('negatif untuk saldo minus', () {
      expect(Money.parseOne('-573K'), -573000);
    });

    group('angka raksasa — bug saldo jadi minus', () {
      // Dilaporkan 2026-08-09: masukkan angka belasan digit, tambah 1 lagi,
      // saldonya berubah NEGATIF. Dua sebab bertumpuk, dan keduanya diam:
      //   1. double hanya eksak sampai ~2^53, jadi 16 digit dibulatkan sendiri
      //   2. pembulatan angka raksasa MENEMPEL di batas int64, lalu penjumlahan
      //      berikutnya melingkar jadi negatif

      test('bilangan bulat panjang dibaca PERSIS, tidak dibulatkan', () {
        // Inilah yang dulu jadi 10000000000000000.
        expect(Money.parseOne('999999999999999'), 999999999999999);
      });

      test('di atas batas DITOLAK, bukan dijepit ke nilai terbesar', () {
        // Menjepit ke int64 max justru yang menyebabkan bug: sesudah dijepit,
        // menambah apa pun membuatnya melingkar.
        expect(Money.parseOne('9999999999999999'), isNull);
        expect(Money.parseOne('9999999999999999999'), isNull);
        expect(Money.parseOne('99999999999999999999'), isNull);
        expect(Money.parseOne('9999 juta juta'), isNull);
      });

      test('batasnya sendiri masih diterima', () {
        expect(Money.parseOne('999999999999999'), Money.maks);
        expect(Money.parseOne('-999999999999999'), -Money.maks);
      });

      test('menjumlah dua nominal sah tak pernah melingkar', () {
        // Ini gejala yang dilaporkan, diuji langsung.
        final a = Money.parseOne('999999999999999')!;
        final b = Money.parseOne('1')!;
        expect(
          a + b,
          greaterThan(a),
          reason: 'penjumlahan melingkar jadi minus',
        );
        expect(a + b, isPositive);
      });

      test('yang ditolak tidak ikut ke daftar transaksi', () {
        // parseList membuang yang tak terbaca — dan UI-nya sekarang menghitung
        // selisihnya lalu memberi tahu, bukan menelannya diam-diam.
        expect(Money.parseList('10rb + 99999999999999999999 + 20rb'), [
          10000,
          20000,
        ]);
      });
    });
  });

  // ══ arus kas & log terlipat ═════════════════════════════════════════════

  // ══ rekaman yang masih berjalan ═════════════════════════════════════════

  group('rekaman yang MASIH berjalan tak direbut', () {
    Future<(AppState, String)> siapkan() async {
      final c = Catatan(judul: 'Ekonometrika');
      final s = Store.bawaan()..catatan.add(c);
      final folder = await Store.folderCatatan(c.tajuk);
      Directory(folder).createSync(recursive: true);
      final jalur = '$folder/2026-08-27 20.12.02.m4a';
      File(jalur).writeAsBytesSync(List.filled(3 * 1024 * 1024, 0));
      await Store.tandaiRekamJalan(
        blokId: c.id,
        jalur: jalur,
        mulaiMs: DateTime.now().millisecondsSinceEpoch - 60000,
      );
      return (s, jalur);
    }

    test('tidak didaftarkan selagi layanannya masih merekam', () async {
      // Ini akar berkas tumpang tindih 27 Agustus 2026. Berkas yang MASIH
      // ditulis didaftarkan sebagai rekaman selesai, penandanya dihapus, dan
      // sesudah itu tak ada yang tahu ada rekaman berjalan.
      final (s, _) = await siapkan();
      expect(await Store.pulihkanRekaman(s, sedangJalan: true), isNull);
      expect(
        s.catatan.single.rekaman,
        isEmpty,
        reason: 'berkas yang masih ditulis didaftarkan sebagai selesai',
      );
    });

    test('penandanya TIDAK dihapus, karena masih dibutuhkan', () async {
      // Kalau penandanya hilang, aplikasi yang mati sesudah ini kehilangan
      // satu-satunya petunjuk ke berkas yang sedang direkam.
      final (s, jalur) = await siapkan();
      await Store.pulihkanRekaman(s, sedangJalan: true);

      final tanda = await Store.bacaTandaRekam();
      expect(tanda, isNotNull, reason: 'penanda dihapus padahal masih merekam');
      expect(tanda!.jalur, jalur);
    });

    test('sesudah benar-benar berhenti, barulah dipulihkan', () async {
      final (s, jalur) = await siapkan();
      expect(
        await Store.pulihkanRekaman(s, sedangJalan: false),
        'Ekonometrika',
      );
      expect(s.catatan.single.rekaman.single.berkas, jalur);
      expect(
        await Store.bacaTandaRekam(),
        isNull,
        reason: 'penanda harus dibuang sesudah rekamannya terdaftar',
      );
    });

    test('penanda bisa dibaca tanpa mengubah apa pun', () async {
      final (s, jalur) = await siapkan();
      final a = await Store.bacaTandaRekam();
      final b = await Store.bacaTandaRekam();
      expect(a!.jalur, jalur);
      expect(b!.blokId, s.catatan.single.id);
      expect(a.mulaiMs, greaterThan(0));
    });

    test('penanda cacat dibaca sebagai tak ada, bukan melempar', () async {
      expect(await Store.bacaTandaRekam(), isNull);
    });

    test('sapuan melewati berkas yang sedang direkam', () async {
      // Ukurannya masih bertambah — durasi apa pun yang dihitung darinya
      // salah, dan entri itu akan bertabrakan dengan entri sungguhan yang
      // dibuat saat rekamannya berhenti.
      final (s, jalur) = await siapkan();
      expect(await Store.sapuBerkasYatim(s, kecuali: jalur), 0);
      expect(s.catatan.single.rekaman, isEmpty);

      // Tanpa pengecualian, ia memang akan tersapu — itu yang harus dihindari.
      expect(await Store.sapuBerkasYatim(s), 1);
    });
  });

  group('entri hantu dibuang', () {
    Future<(AppState, Catatan, String)> siapkan() async {
      final c = Catatan(judul: 'Ekonometrika');
      final s = Store.bawaan()..catatan.add(c);
      final folder = await Store.folderCatatan(c.tajuk);
      Directory(folder).createSync(recursive: true);
      final jalur = '$folder/2026-08-24 09.00.00.m4a';
      File(jalur).writeAsBytesSync(List.filled(30000, 0));
      c.rekaman.add(
        Rekaman(nama: '2026-08-24 09.00.00', berkas: jalur, durasiMs: 2500),
      );
      return (s, c, folder);
    }

    test('entri yang berkasnya dipindah ikut dibuang', () async {
      final (s, c, _) = await siapkan();
      File(c.rekaman.single.berkas).deleteSync();

      expect(await Store.sapuEntriHantu(s), 1);
      expect(c.rekaman, isEmpty);
    });

    test('entri yang berkasnya masih ada TIDAK disentuh', () async {
      final (s, c, _) = await siapkan();
      expect(await Store.sapuEntriHantu(s), 0);
      expect(c.rekaman.length, 1);
    });

    test('folder yang tak ada berarti TIDAK TAHU, bukan hilang', () async {
      // Bahaya sesungguhnya bukan berkas yang hilang, melainkan folder yang
      // gagal dibaca sesaat — kartu SD belum ter-mount, izin sedang dicabut.
      // Kalau itu ditafsirkan sebagai "semua hilang", seluruh rekaman kuliah
      // lenyap dalam satu kali buka aplikasi.
      final (s, c, folder) = await siapkan();
      Directory(folder).deleteSync(recursive: true);

      expect(
        await Store.sapuEntriHantu(s),
        0,
        reason: 'folder tak terbaca dipakai sebagai alasan menghapus',
      );
      expect(c.rekaman.length, 1);
    });

    test('berkas yang sedang direkam dikecualikan', () async {
      final (s, c, _) = await siapkan();
      final jalur = c.rekaman.single.berkas;
      File(jalur).deleteSync();
      expect(await Store.sapuEntriHantu(s, kecuali: jalur), 0);
      expect(c.rekaman.length, 1);
    });

    test('foto dan lampiran ikut disapu, bukan cuma rekaman', () async {
      final (s, c, folder) = await siapkan();
      c.foto.add(Foto(nama: 'papan', berkas: '$folder/papan.jpg'));
      c.lampiran.add(
        Lampiran(nama: 'Materi.pdf', berkas: '$folder/Materi.pdf', ukuran: 10),
      );

      expect(await Store.sapuEntriHantu(s), 2);
      expect(c.foto, isEmpty);
      expect(c.lampiran, isEmpty);
      expect(c.rekaman.length, 1, reason: 'yang berkasnya ada ikut terbuang');
    });
  });

  // ══ fondasi isi berjenis (5.0.2) ════════════════════════════════════════




  // ══ FAQ ═════════════════════════════════════════════════════════════════

  group('FAQ', () {
    Future<void> panggung(WidgetTester tester, {String? fokus}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: FaqScreen(fokus: fokus),
        ),
      );
      await tester.pumpAndSettle();
    }

    test('id tiap butir unik', () {
      // Tautan yang menunjuk id kembar akan membuka butir yang salah, dan
      // tidak ada galat apa pun yang menandainya.
      final id = kFaq.map((e) => e.id).toList();
      expect(id.length, id.toSet().length, reason: 'ada id FAQ yang kembar');
    });

    test('tiap butir punya pertanyaan dan jawaban', () {
      for (final b in kFaq) {
        expect(b.id.trim(), isNotEmpty);
        expect(b.tanya.trim(), isNotEmpty, reason: '${b.id} tanpa pertanyaan');
        expect(b.jawab.trim(), isNotEmpty, reason: '${b.id} tanpa jawaban');
        expect(b.kategori.trim(), isNotEmpty, reason: '${b.id} tanpa kategori');
      }
    });

    test('pertanyaannya berupa pertanyaan', () {
      // FAQ yang butirnya berupa judul topik ("Penyimpanan data") memaksa
      // orang menebak apakah jawabannya menyangkut yang ia cari. Pertanyaan
      // utuh bisa dicocokkan langsung dengan yang ada di kepalanya.
      for (final b in kFaq) {
        expect(
          b.tanya.trim().endsWith('?'),
          isTrue,
          reason: '${b.id} bukan kalimat tanya: "${b.tanya}"',
        );
      }
    });

    test('tak ada tanda pisah panjang di isi yang dibaca pemakai', () {
      // Aturan bahasa 5.0.2: tanda pisah em dipakai penulisan mesin, dan di
      // layar aplikasi ia terbaca asing.
      for (final b in kFaq) {
        expect(b.tanya.contains('—'), isFalse, reason: '${b.id} tanya');
        expect(b.jawab.contains('—'), isFalse, reason: '${b.id} jawab');
      }
    });

    testWidgets('semua butir terlipat saat dibuka tanpa fokus', (tester) async {
      // FAQ yang tergelar seluruhnya cuma memindahkan tumpukan teks dari
      // banyak halaman ke satu halaman.
      await panggung(tester);
      expect(find.text(kFaq.first.tanya), findsOneWidget);
      expect(find.text(kFaq.first.jawab), findsNothing);
    });

    testWidgets('sekali ketuk membuka jawabannya', (tester) async {
      await panggung(tester);
      await tester.tap(find.text(kFaq.first.tanya));
      await tester.pumpAndSettle();
      expect(find.text(kFaq.first.jawab), findsOneWidget);
    });

    testWidgets('dibuka dengan fokus, butir itu sudah terbuka', (tester) async {
      // Tanpa ini, tautan "Kenapa begini?" mendaratkan orang di daftar panjang
      // dan ia harus mencari sendiri apa yang barusan ia tanyakan.
      const id = 'kunci-aplikasi';
      final butir = kFaq.firstWhere((e) => e.id == id);
      await panggung(tester, fokus: id);
      // Digulir sendiri oleh halaman, jadi pertanyaannya sudah terlihat.
      expect(find.text(butir.tanya), findsOneWidget);
      expect(
        find.text(butir.jawab),
        findsOneWidget,
        reason:
            'butir yang difokus harus sudah terbuka, bukan cuma '
            'tergulir ke posisinya',
      );
    });

    testWidgets('fokus ke id yang tak ada tidak menumbangkan halaman', (
      tester,
    ) async {
      await panggung(tester, fokus: 'id-yang-tak-pernah-ada');
      expect(find.text('FAQ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dua butir bisa terbuka bersamaan', (tester) async {
      // Orang yang membandingkan dua jawaban tak seharusnya kehilangan yang
      // pertama saat membuka yang kedua.
      await panggung(tester);
      // Digulir lebih dulu: daftar hanya membangun butir yang terlihat, dan
      // findsNothing atas widget yang belum dibangun terbaca persis sama
      // dengan "fiturnya tak ada".
      final daftar = cariDaftarTerpanjang(tester);
      expect(daftar, isNotNull);
      for (final b in [kFaq[0], kFaq[1]]) {
        await tester.scrollUntilVisible(
          find.text(b.tanya),
          200,
          scrollable: find.byWidget(daftar!.widget),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(b.tanya));
        await tester.pumpAndSettle();
      }
      // Digulir BALIK ke butir pertama. Butir yang keluar layar dibuang dari
      // pohon, jadi memeriksa keduanya sekaligus tanpa menggulir akan gagal
      // karena alasan yang tak ada hubungannya dengan yang sedang diuji.
      for (final b in [kFaq[0], kFaq[1]]) {
        await tester.scrollUntilVisible(
          find.text(b.jawab),
          // Ke atas untuk yang pertama, lalu ke bawah untuk yang kedua.
          identical(b, kFaq[0]) ? -200 : 200,
          scrollable: find.byWidget(daftar!.widget),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(b.jawab),
          findsOneWidget,
          reason: 'membuka butir kedua menutup butir pertama',
        );
      }
    });

    testWidgets('TautanFaq membuka FAQ pada butir yang ditunjuk', (
      tester,
    ) async {
      const id = 'rekam-terputus';
      final butir = kFaq.firstWhere((e) => e.id == id);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: const Scaffold(body: Center(child: TautanFaq(id))),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kenapa begini?'));
      await tester.pumpAndSettle();

      expect(find.text(butir.tanya), findsOneWidget);
      expect(find.text(butir.jawab), findsOneWidget);
    });

    testWidgets('About punya pintu ke FAQ tanpa perlu digulir', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: const AboutScreen()),
      );
      await tester.pumpAndSettle();

      final tombol = find.text('Pertanyaan yang sering muncul');
      expect(
        tombol,
        findsOneWidget,
        reason: 'pintu ke FAQ harus terlihat tanpa menggulir',
      );

      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(find.text('FAQ'), findsOneWidget);
    });
  });

  // ══ penjaga bahasa & tautan (5.0.2) ═════════════════════════════════════

  group('tautan FAQ dan bahasa layar', () {
    /// Baris kode yang BENAR-BENAR tampil ke pemakai.
    ///
    /// Komentar dilewati: yang dibaca orang cuma isi string. Menyapu komentar
    /// sekalian berarti ratusan baris ikut berubah tanpa ada yang melihatnya,
    /// dan perubahan yang sesungguhnya penting jadi tenggelam di antaranya.
    List<(String, int, String)> barisTampil(List<String> berkas) {
      final out = <(String, int, String)>[];
      for (final path in berkas) {
        final f = File(path);
        if (!f.existsSync()) continue;
        final baris = f.readAsStringSync().split('\n');
        var blok = false;
        for (var i = 0; i < baris.length; i++) {
          final s = baris[i].trim();
          if (s.startsWith('/*')) blok = true;
          if (blok) {
            if (s.contains('*/')) blok = false;
            continue;
          }
          if (s.startsWith('//')) continue;
          final kode = baris[i].replaceAll(RegExp(r'//.*$'), '');
          out.add((path, i + 1, kode));
        }
      }
      return out;
    }

    List<String> semuaDart() {
      final out = <String>[];
      for (final e in Directory('lib').listSync(recursive: true)) {
        if (e is File && e.path.endsWith('.dart')) {
          out.add(e.path.replaceAll(r'\', '/'));
        }
      }
      return out;
    }

    test('setiap TautanFaq menunjuk butir yang benar-benar ada', () {
      // Tautan ke id yang tak ada TIDAK melempar galat: FAQ cuma terbuka di
      // puncak seolah tak terjadi apa-apa. Kegagalan yang paling mudah lolos
      // dari pemeriksaan manual, karena halamannya tetap terlihat wajar.
      final id = kFaq.map((e) => e.id).toSet();
      final pola = RegExp(r"TautanFaq\(\s*'([^']+)'");
      final dipakai = <String>[];

      for (final (path, nomor, kode) in barisTampil(semuaDart())) {
        for (final m in pola.allMatches(kode)) {
          final dituju = m.group(1)!;
          dipakai.add(dituju);
          expect(
            id.contains(dituju),
            isTrue,
            reason: '$path:$nomor menautkan id FAQ yang tak ada: "$dituju"',
          );
        }
      }

      expect(
        dipakai,
        isNotEmpty,
        reason: 'tak ada satu pun TautanFaq terpasang; uji ini jadi hampa',
      );
    });

    test(
      'halaman yang sudah dibersihkan tak lagi memakai tanda pisah panjang',
      () {
        // Daftar ini SENGAJA tumbuh satu per satu, bukan langsung seluruh
        // aplikasi. Halaman yang belum digarap tak boleh membuat uji ini merah,
        // karena uji merah yang dibiarkan berhari-hari berhenti dibaca orang.
        //
        // Sejak 5.0.2 daftarnya SELURUH berkas di lib/. Ditulis satu per satu,
        // bukan dipindai otomatis, supaya berkas baru harus didaftarkan sadar
        // oleh penulisnya: daftar yang tumbuh sendiri akan diam-diam memaafkan
        // berkas yang belum pernah diperiksa siapa pun.
        const sudahBersih = [
          'lib/tutorial.dart',
          'lib/screens/about.dart',
          'lib/screens/pembuka.dart',
          'lib/tips.dart',
          'lib/rekam.dart',
          'lib/berkas.dart',
          'lib/hitung.dart',
          'lib/money.dart',
          'lib/sholat.dart',
          'lib/store.dart',
          'lib/personal.dart',
          'lib/kunci.dart',
          'lib/shell.dart',
          'lib/widgets/tanda_block.dart',
          'lib/halaman.dart',
          'lib/main.dart',
          'lib/models.dart',
          'lib/impor_data.dart',
          'lib/theme.dart',
          'lib/screens/personalitas.dart',
          'lib/screens/faq.dart',
          'lib/screens/settings.dart',
          'lib/screens/storage.dart',
          'lib/screens/backup.dart',
          'lib/screens/izin.dart',
          'lib/screens/sholat.dart',
          'lib/screens/pengingat.dart',
          'lib/screens/catatan.dart',
          'lib/screens/koleksi.dart',
          'lib/screens/simpan_dokumen.dart',
          'lib/screens/impor_bagikan.dart',
          'lib/screens/workspace.dart',
          'lib/screens/kunci.dart',
          'lib/pemilih_waktu.dart',
          'lib/todo.dart',
          'lib/migrasi_workspace.dart',
          'lib/widgets/todo_card.dart',
          'lib/widgets/todo_dialog.dart',
          'lib/screens/todo_riwayat.dart',
          'lib/screens/urutan_task.dart',
          'lib/arsip_data.dart',
          'lib/widgets/dialog_reset.dart',
          'lib/pengingat_tugas.dart',
          'lib/widgets/ingat_dialog.dart',
        ];

        for (final (path, nomor, kode) in barisTampil(sudahBersih)) {
          // Baris yang MEMBACA tulisan orang dikecualikan.
          //
          // Aturan "tanpa tanda pisah panjang" berlaku untuk kalimat yang
          // DITULIS aplikasi, bukan untuk pola yang MENGENALI apa yang diketik
          // pemakai. Penghapus penanda daftar dan pengurai pemisah sumber quote
          // justru harus tetap mengenali tanda itu, karena orang memang
          // mengetikkannya saat menempel dari tempat lain.
          if (kode.contains('RegExp(')) continue;

          expect(
            kode.contains('—'),
            isFalse,
            reason: '$path:$nomor masih memakai tanda pisah panjang:\n$kode',
          );
        }
      },
    );

    test('istilah aplikasi tidak diterjemahkan', () {
      // Aturan bahasa: ISTILAH bahasa Inggris, KALIMAT bahasa Indonesia.
      // Quote, FYI, Workspace, dan Self Affirmation adalah nama benda di dalam
      // aplikasi; menerjemahkannya membuat orang harus menghafal dua nama
      // untuk satu hal yang sama.
      final terlarang = {
        'Kutipan': 'Quote',
        'Ruang Kerja': 'Workspace',
        'Afirmasi Diri': 'Self Affirmation',
      };
      for (final (path, nomor, kode) in barisTampil(semuaDart())) {
        for (final e in terlarang.entries) {
          expect(
            kode.contains("'${e.key}'"),
            isFalse,
            reason:
                '$path:$nomor memakai "${e.key}", '
                'seharusnya tetap "${e.value}"',
          );
        }
      }
    });
  });

  // ══ teks pemakai tidak dipotong (5.0.2) ═════════════════════════════════


  // ══ kartu bacaan: dulu kepala Workspace, kini kartu koleksi ═════════════
  //
  // HeaderRotator (kepala Workspace yang memutar Quote/FYI sendiri) DIBUANG 5
  // Nov 2026 bersama kode mati lainnya: sejak tahap 5 yang memutar entri
  // adalah kartu koleksi di Workspace (KartuDaftar), yang diuji di grup
  // "Tahap 5". Uji lamanya ikut pergi; yang tersisa di sini satu hal yang
  // masih bisa salah — putaran tak lagi punya kendali global di Settings.


  // ══ pemilih warna bebas (5.0.2) ═════════════════════════════════════════


  // ══ angka pada grafik arus kas (5.0.2) ══════════════════════════════════

  // ══ pengaturan layar pembuka (5.0.2) ════════════════════════════════════

  group('setelan layar pembuka', () {
    test('berkas state lama tetap berperilaku persis sama', () {
      // Berkas dari versi sebelum 5.0.2 tak punya ketiga setelan ini. Bawaan
      // yang berbeda dari perilaku lama berarti pembaruan aplikasi diam-diam
      // mengubah sesuatu yang tak pernah disentuh pemiliknya.
      final s = Settings.fromJson(const {});
      expect(s.pembukaMs, 3600);
      expect(s.pembukaTips, isTrue);
      expect(s.pembukaTeks, '');
    });

    test('setelannya ikut tersimpan dan terbaca kembali', () {
      final a = Settings.fromJson(const {})
        ..pembukaMs = 1200
        ..pembukaTips = false
        ..pembukaTeks = 'Mulai satu hal saja';
      final b = Settings.fromJson(a.toJson());
      expect(b.pembukaMs, 1200);
      expect(b.pembukaTips, isFalse);
      expect(b.pembukaTeks, 'Mulai satu hal saja');
    });

    testWidgets('kalimat sendiri menggantikan tips bawaan', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: PembukaScreen(
            onSelesai: () {},
            lamaMs: 600,
            teksSendiri: 'Kalimatku sendiri',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Kalimatku sendiri'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('tips bisa dimatikan tanpa mematikan jedanya', (tester) async {
      // Dua setelan terpisah dengan sengaja: ada yang ingin peralihannya tetap
      // halus, tapi tanpa kalimat yang menuntut dibaca tiap kali.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: PembukaScreen(
            onSelesai: () {},
            lamaMs: 600,
            tips: false,
            teksSendiri: 'Kalimatku sendiri',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Kalimatku sendiri'), findsNothing);
      expect(
        find.byType(LinearProgressIndicator),
        findsOneWidget,
        reason: 'jedanya ikut hilang padahal cuma tipsnya yang dimatikan',
      );
      await tester.pumpAndSettle();
    });

    testWidgets('jeda terlalu pendek dinaikkan ke batas bawah', (tester) async {
      // Jeda di bawah 400 ms bukan peralihan melainkan kedipan: layar sempat
      // digambar lalu langsung diganti, dan yang terlihat cuma kerlip yang
      // terbaca seperti aplikasi tersendat.
      var selesai = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: PembukaScreen(onSelesai: () => selesai = true, lamaMs: 50),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(selesai, isFalse, reason: 'jedanya lebih pendek dari batas bawah');
      await tester.pumpAndSettle();
      expect(selesai, isTrue);
    });

    testWidgets('seksinya ada di Settings', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s = Store.bawaan();
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            home: SettingsScreen(state: s),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      final daftar = cariDaftarTerpanjang(tester);
      expect(daftar, isNotNull);
      await tester.scrollUntilVisible(
        find.text('Lama layar pembuka'),
        300,
        scrollable: find.byWidget(daftar!.widget),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lama layar pembuka'), findsOneWidget);
      expect(find.text('Tampilkan tips'), findsOneWidget);
      expect(
        find.text('3,6 detik'),
        findsOneWidget,
        reason: 'lamanya tak terbaca dalam satuan yang dipahami orang',
      );
    });
  });

  // ══ riwayat versi dilipat (5.0.2) ═══════════════════════════════════════

  group('riwayat versi di About', () {
    Future<void> panggung(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: const AboutScreen()),
      );
      await tester.pumpAndSettle();
    }

    Future<void> gulirKe(WidgetTester tester, Finder f) async {
      final daftar = cariDaftarTerpanjang(tester);
      expect(daftar, isNotNull, reason: 'tak ada daftar yang bisa digulir');
      final geser = find.byWidget(daftar!.widget);
      // maxScrolls 300 (bawaannya 50): sejak 7.6.1 halaman About jauh lebih
      // panjang (kartu baru, dan catatan rilis terbaru yang tergelar memuat
      // tujuh belas butir), sehingga judul "Riwayat versi" dan tombol di
      // bawahnya tak terjangkau dalam 50 gulir. Yang diuji tetap sama.
      try {
        await tester.scrollUntilVisible(
          f,
          300,
          scrollable: geser,
          maxScrolls: 300,
        );
      } catch (_) {
        await tester.scrollUntilVisible(
          f,
          -300,
          scrollable: geser,
          maxScrolls: 300,
        );
      }
      await tester.pumpAndSettle();
    }

    test('versi yang sedang dipakai ada di riwayat', () {
      // Kalau tidak, yang tergelar jatuh ke entri pertama, dan orang membaca
      // catatan rilis yang bukan miliknya.
      expect(
        kRiwayat.any((v) => v.$1 == kVersi),
        isTrue,
        reason: 'kVersi $kVersi tak punya entri di kRiwayat',
      );
    });

    testWidgets('versi terbaru tergelar, yang lama tidak', (tester) async {
      await panggung(tester);
      final terbaru = kRiwayat.firstWhere((v) => v.$1 == kVersi);
      final lama = kRiwayat.firstWhere((v) => v.$1 != kVersi);

      // Judul seksi digambar HURUF BESAR oleh Seksi(), bukan seperti yang
      // ditulis di kode. Mencarinya apa adanya akan gagal dengan "No element"
      // yang tak menyebut sebabnya sama sekali.
      await gulirKe(tester, find.text('RIWAYAT VERSI'));
      expect(
        find.text(terbaru.$2),
        findsOneWidget,
        reason: 'judul rilis terbaru tak tergelar',
      );
      expect(
        find.text(lama.$2),
        findsNothing,
        reason: 'riwayat lama sudah tergelar padahal belum ditekan',
      );
    });

    testWidgets('jumlah versi lama terbaca sebelum dibuka', (tester) async {
      await panggung(tester);
      await gulirKe(tester, find.text('Tampilkan versi sebelumnya'));
      expect(find.text('${kRiwayat.length - 1} versi'), findsOneWidget);
    });

    testWidgets('sekali ketuk, riwayat lama muncul', (tester) async {
      await panggung(tester);
      await gulirKe(tester, find.text('Tampilkan versi sebelumnya'));
      await tester.tap(find.text('Tampilkan versi sebelumnya'));
      await tester.pumpAndSettle();

      expect(find.text('Sembunyikan versi sebelumnya'), findsOneWidget);
      final lama = kRiwayat.firstWhere((v) => v.$1 != kVersi);
      await gulirKe(tester, find.text(lama.$2));
      expect(find.text(lama.$2), findsOneWidget);
    });
  });


  // ══ tanggal hari ini mengikuti HP, dan ketukan notifikasi ═══════════════


  // ══ teks rilis 5.8.6: versi, catatan rilis, About, tutorial, FAQ ══════════


  // ══ teks rilis 6.6.2 (Workspace v2): versi, catatan rilis, About ═════════



  // ══ Workspace v2 tahap 1: data To Do Block, berkas, migrasi, Next Day ══
  //
  // Keputusan terkunci 2026-10-03 (keputusan-workspace-v2.md) dan rancangan
  // final RANCANGAN-WORKSPACE-V2.md. ID di awal nama uji = ID di rencana uji
  // rancangan (bagian 15). Yang bertanda (S) dibuktikan dengan sabotase.



  group('Workspace v2: migrasi data lama', () {
    String jalur(String p) => '${tmp.path}/$p';

    /// Tulis state lama dan satu snapshot lama; kembalikan byte state-nya.
    List<int> pasangLama([Map<String, dynamic>? j]) {
      final raw = utf8.encode(jsonEncode(j ?? _fixtureLama()));
      File(jalur('state.json')).writeAsBytesSync(raw);
      File(jalur('Data/2026/10/2026-10-04.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync('{"tanggal": "2026-10-04", "lama": true}');
      return raw;
    }

    List<Directory> arsip() {
      final d = Directory(jalur('Data/Arsip-lama'));
      if (!d.existsSync()) return [];
      return d.listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
    }

    Map<String, dynamic> bacaJson(String path) =>
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

    test('M1 fixture 6.6.1: tak ada yang hilang, arsip persis (S)', () async {
      final lama = _fixtureLama();
      final raw = pasangLama(lama);

      final s = await Store.load();
      expect(s.skemaWorkspace, 2);
      expect(s.blocks.map((b) => b.id), ['t1', 't2', 't3', 't4']);

      // state.json baru.
      final st = bacaJson(jalur('state.json'));
      expect(
        st.keys,
        ['tanggal', 'skemaWorkspace', 'settings', 'blocks', 'catatan'],
        reason: 'kunci state.json salah, atau pool/riwayat masih tertulis',
      );
      for (final k in ['tanggal', 'catatan']) {
        expect(st[k], lama[k], reason: '$k berubah karena migrasi');
      }
      // Kunci `aksen` milik Settings dihapus di tahap 5 (item 24): fixture
      // lama masih membawanya, dan satu-satunya yang boleh hilang itu.
      expect(
        st['settings'],
        {...(lama['settings'] as Map)}..remove('aksen'),
        reason: 'settings berubah karena migrasi',
      );
      // Ringkasan per hari (riwayat) dicabut bersama History dan Statistik:
      // fixture lama masih membawanya, dibaca lalu tak ditulis lagi.
      final blokLama = (lama['blocks'] as List).cast<Map<String, dynamic>>();
      expect(
        st['blocks'],
        [
          {
            'id': 't1',
            'type': 'todo',
            'name': 'Rumah',
            'order': 0,
            'createdAt': 1757000000000,
          },
          {
            'id': 't2',
            'type': 'todo',
            'name': 'Kampus',
            'order': 1,
            'createdAt': 1757000000001,
          },
          {
            'id': 't3',
            'type': 'todo',
            'name': 'Lama',
            'order': 2,
            'createdAt': 1757000000002,
            'archivedAt': 1758000000000,
          },
          {
            'id': 't4',
            'type': 'todo',
            'name': 'Kuno',
            'order': 3,
            'createdAt': 1757000000003,
          },
        ],
        reason: 'block To Do tak ramping, atau block Financial masih tertulis',
      );

      // Isi folder tiap block.
      List<Map<String, dynamic>> task(String id) =>
          (bacaJson(jalur('Data/Todo/$id/belum.json'))['task'] as List)
              .cast<Map<String, dynamic>>();
      List<Map<String, dynamic>> entri(String id) =>
          (bacaJson(jalur('Data/Todo/$id/selesai.json'))['entri'] as List)
              .cast<Map<String, dynamic>>();
      expect(task('t1'), [
        {
          'id': 'a',
          'teks': 'Buka blokiran rekening',
          'jenis': 'once',
          'createdAt': 1758800000000,
          'terbuka': true,
          'jumlahSelesai': 0,
        },
        {
          'id': 'x',
          'teks': 'Kumpul tugas',
          'jenis': 'once',
          'createdAt': 1759000000000,
          'terbuka': true,
          'jumlahSelesai': 0,
        },
      ], reason: 'task block Rumah tak persis');
      expect(
        entri('t1'),
        [
          {
            'id': 'm-b',
            'status': 'selesai',
            'taskId': 'b',
            'teks': 'Bayar listrik',
            'jenis': 'once',
            'at': _ms(2026, 10, 5, 10),
            'hari': '2026-10-05',
            'task': {
              'id': 'b',
              'teks': 'Bayar listrik',
              'jenis': 'once',
              'createdAt': 1758900000000,
              'terbuka': true,
              'jumlahSelesai': 0,
            },
            'sumber': 'migrasi',
          },
        ],
        reason:
            'tugas Pool yang sudah selesai tak tercatat sekali di block pertama',
      );
      expect(
        task('t2').map((t) => (t['id'], t['teks'], t['createdAt'])),
        [('x-t2', 'Kumpul tugas', 1759000000000)],
        reason: 'tugas yang dipakai dua block tak disalin terpisah',
      );
      expect(entri('t2'), isEmpty);
      expect(task('t3'), isEmpty, reason: 'block arsip dianggap merujuk tugas');
      expect(entri('t3'), isEmpty);
      expect(task('t4').map((t) => t['id']), [
        'd',
      ], reason: 'rujukan di note terlewat');
      for (final id in ['t1', 't2', 't3', 't4']) {
        expect(File(jalur('Data/Todo/$id/README.txt')).existsSync(), isTrue);
      }

      // Arsip.
      expect(arsip(), hasLength(1));
      final a = arsip().single.path;
      final cap = a.split(RegExp(r'[\\/]')).last;
      expect(
        File('$a/state-sebelum-migrasi.json').readAsBytesSync(),
        raw,
        reason: 'salinan state lama tak identik byte demi byte',
      );
      final pool = bacaJson('$a/pool-lama.json');
      final poolLama = (lama['pool'] as List).cast<Map<String, dynamic>>();
      Map<String, dynamic> p(String id) =>
          poolLama.firstWhere((e) => e['id'] == id);
      expect((pool['format'], pool['versi']), ('pdr-pool-lama', 1));
      expect(
        pool['todo'],
        [p('c'), p('e')],
        reason: 'tugas Pool yang tak dipakai block aktif hilang atau berubah',
      );
      expect(pool['sudahSelesai'], [p('g')]);
      final blocks = bacaJson('$a/blocks-lama.json');
      expect(
        (blocks['format'], blocks['tanggalPdr']),
        ('pdr-blocks-lama', '2026-10-05'),
      );
      expect(blocks['blocks'], [
        for (final id in ['c1', 's1', 'n1'])
          blokLama.firstWhere((b) => b['id'] == id),
      ]);
      expect(blocks['todoAsli'], [
        for (final id in ['t1', 't2', 't3', 't4'])
          blokLama.firstWhere((b) => b['id'] == id),
      ]);
      expect(
        File('$a/README.txt').readAsStringSync(),
        '''Arsip data lama Personal Daily Record
Dibuat otomatis pada $cap saat Workspace diperbarui.

Isi folder ini:
- state-sebelum-migrasi.json: salinan utuh state.json persis sebelum
  pembaruan. Semua data lama ada di sini.
- pool-lama.json: task To Do Pool yang tidak dipakai To Do Block mana pun.
  Bagian "todo" berisi yang belum selesai dan bisa dimasukkan lagi lewat
  tombol Impor di halaman Koleksi. Bagian "sudahSelesai" hanya catatan.
- blocks-lama.json: block jenis lain (Checklist, Note, Hybrid, Schedule)
  yang tidak lagi tampil di Workspace, dan bentuk asli setiap To Do Block
  sebelum diperbarui.

Aplikasi tidak pernah membaca atau mengubah folder ini. Hanya tombol
Bersihkan file lama di Settings yang bisa menghapusnya, sesudah kamu
mengetik RESET. Kamu boleh menyimpannya, memindahkannya, atau
menghapusnya sendiri lewat file manager kapan saja.
''',
      );
      expect(
        RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}\.\d{2}\.\d{2}$').hasMatch(cap),
        isTrue,
        reason: 'nama folder arsip bukan cap waktu',
      );

      // Snapshot lama tak tersentuh.
      expect(
        File(jalur('Data/2026/10/2026-10-04.json')).readAsStringSync(),
        '{"tanggal": "2026-10-04", "lama": true}',
      );

      // Hitungan hari ini.
      final d = Store.hitungHariIni(s);
      expect((d.selesai, d.total), (1, 5));
    });

    test('M2 idempoten: dimuat dua kali, satu arsip, tak ada yang ditulis '
        'ulang (S)', () async {
      pasangLama();
      final s1 = await Store.load();
      final isiSebelum = _isiFolder(Directory(jalur('Data')));
      final stateSebelum = File(jalur('state.json')).readAsStringSync();

      final s2 = await Store.load();
      expect(arsip(), hasLength(1), reason: 'migrasi berjalan dua kali');
      expect(
        _isiFolder(Directory(jalur('Data'))),
        isiSebelum,
        reason: 'muat kedua menulis ulang berkas',
      );
      expect(File(jalur('state.json')).readAsStringSync(), stateSebelum);
      expect(
        jsonEncode({
          for (final e in s2.todo.entries)
            e.key: [e.value.belumJson(), e.value.selesaiJson()],
        }),
        jsonEncode({
          for (final e in s1.todo.entries)
            e.key: [e.value.belumJson(), e.value.selesaiJson()],
        }),
      );

      await Store.save(s2);
      expect(
        _isiFolder(Directory(jalur('Data'))),
        isiSebelum,
        reason: 'simpan tanpa perubahan menulis ulang berkas',
      );
      expect(File(jalur('state.json')).readAsStringSync(), stateSebelum);
    });

    test(
      'M3 gagal di tengah: state.json lama utuh, berhasil saat diulang (S)',
      () async {
        final raw = pasangLama();
        File(jalur('Data/Todo')).writeAsStringSync('sumbat: bukan folder');

        await expectLater(
          Store.load(),
          throwsA(isA<MigrasiGagal>()),
          reason: 'migrasi yang gagal ditelan, lalu state kosong dikembalikan',
        );
        expect(
          File(jalur('state.json')).readAsBytesSync(),
          raw,
          reason: 'state.json lama berubah walau migrasi gagal',
        );
        expect(
          File(jalur('Data/2026/10/2026-10-04.json')).readAsStringSync(),
          contains('"lama": true'),
        );

        File(jalur('Data/Todo')).deleteSync();
        final s = await Store.load();
        expect(s.skemaWorkspace, 2);
        expect(s.todo['t1']!.task.map((t) => t.id), ['a', 'x']);
        expect(
          arsip(),
          hasLength(2),
          reason: 'percobaan kedua memakai ulang folder arsip yang pertama',
        );
        for (final d in arsip()) {
          expect(
            File('${d.path}/state-sebelum-migrasi.json').readAsBytesSync(),
            raw,
          );
        }
      },
    );

    test('M4 gagal di awal: tak ada berkas Todo yang tertulis', () async {
      final raw = pasangLama();
      File(jalur('Data/Arsip-lama')).writeAsStringSync('sumbat');
      await expectLater(Store.load(), throwsA(isA<MigrasiGagal>()));
      expect(File(jalur('state.json')).readAsBytesSync(), raw);
      expect(
        Directory(jalur('Data/Todo')).existsSync(),
        isFalse,
        reason: 'berkas Todo tertulis sebelum arsip berhasil dibuat',
      );
    });

    test(
      'M5 folder Data/Todo yang sudah ada dipindah ke todo-tergeser, utuh',
      () async {
        pasangLama();
        final ada = Directory(jalur('Data/Todo/t1'))
          ..createSync(recursive: true);
        File('${ada.path}/belum.json').writeAsStringSync('punyaku');
        File('${ada.path}/catatan-saya.txt').writeAsStringSync('jangan hilang');

        await Store.load();
        final a = arsip().single.path;
        expect(
          File('$a/todo-tergeser/t1/belum.json').readAsStringSync(),
          'punyaku',
        );
        expect(
          File('$a/todo-tergeser/t1/catatan-saya.txt').readAsStringSync(),
          'jangan hilang',
          reason: 'isi folder lama hilang',
        );
        expect(
          File('$a/README.txt').readAsStringSync(),
          contains(
            '- todo-tergeser/: folder Data/Todo yang sudah ada sebelum pembaruan,\n'
            '  dipindah ke sini supaya tidak tertimpa.\n',
          ),
        );
        expect(
          File(jalur('Data/Todo/t1/belum.json')).readAsStringSync(),
          contains('"pdr-todo-belum"'),
        );
        expect(
          File(jalur('Data/Todo/t1/catatan-saya.txt')).existsSync(),
          isFalse,
        );
      },
    );

    test(
      'M6 bentuk sangat lama dan 6.6.1: tak ada yang dikonversi diam-diam',
      () {
        final blocks = <Object?>[
          {
            'id': 'k',
            'type': 'todo',
            'name': 'Kuno',
            'note': 'p1, p2 ,p1',
            'items': [
              {'id': 'i', 'text': 'Item', 'done': true},
            ],
          },
          {
            'id': 'r',
            'type': 'todo',
            'name': 'Revisi',
            'order': 1,
            'poolIds': ['p3'],
            'centang': {'p3': 1},
            'days': {
              'senin': {'menu': '', 'items': [], 'mulai': 480, 'selesai': 540},
            },
            'penempatan': {_senin: []},
          },
          {'type': 'jenis-baru', 'name': 'Asing'},
          'bukan objek',
        ];
        final j = <String, dynamic>{
          'tanggal': _senin,
          'blocks': blocks,
          'pool': [
            {'id': 'p1', 'text': 'Satu'},
            {'id': 'p2', 'text': 'Dua'},
            {'id': 'p3', 'text': 'Tiga'},
            {'text': 'Tanpa id'},
            {'id': 'p1', 'text': 'Satu kembar'},
          ],
        };
        final h = migrasikan(j, kini: 1700000000000);
        expect(
          h.todo.map(
            (i) => '${i.blockId}: ${i.task.map((t) => t.id).join(', ')}',
          ),
          ['k: p1, p2', 'r: p3'],
        );
        expect(
          h.todo.every((i) => i.entri.isEmpty),
          isTrue,
          reason:
              'centang harian 6.6.1 atau item lama dikonversi jadi penyelesaian',
        );
        expect(h.blocksLama['todoAsli'], [blocks[0], blocks[1]]);
        expect(h.blocksLama['blocks'], [blocks[2], blocks[3]]);
        expect((h.state['blocks'] as List).map((b) => (b as Map)['id']), [
          'k',
          'r',
        ]);
        expect(h.state['skemaWorkspace'], 2);
        expect(h.state.containsKey('pool'), isFalse);
        expect(
          h.poolLama['todo'],
          [
            {'text': 'Tanpa id'},
            {'id': 'p1', 'text': 'Satu kembar'},
          ],
          reason: 'tugas Pool tanpa id atau yang kembar hilang',
        );
        expect(h.todo.first.task.first.createdAt, 1700000000000);
        // Deterministik: diulang = sama persis.
        String jejak(HasilMigrasi x) => jsonEncode([
          x.state,
          x.poolLama,
          x.blocksLama,
          [
            for (final i in x.todo) [i.belumJson(), i.selesaiJson()],
          ],
        ]);
        expect(jejak(migrasikan(j, kini: 1700000000000)), jejak(h));
      },
    );

    test('M7 state tanpa To Do: arsip tetap ditulis, penanda 2', () async {
      final f1 = (_fixtureLama()['blocks'] as List).last;
      pasangLama({
        'tanggal': _senin,
        'saldo': 10,
        'blocks': [f1],
        'pool': <Object?>[],
      });
      // Block Financial (f1) dan 'saldo' sudah tak punya tempat sejak fitur
      // uang dihapus: keduanya tidak dibawa ke state baru.
      final s = await Store.load();
      expect(s.skemaWorkspace, 2);
      final a = arsip().single.path;
      expect(bacaJson('$a/pool-lama.json')['sudahSelesai'], isEmpty);
      expect(bacaJson('$a/pool-lama.json')['todo'], isEmpty);
      expect(bacaJson('$a/blocks-lama.json')['blocks'], isEmpty);
      expect(bacaJson('$a/blocks-lama.json')['todoAsli'], isEmpty);
      expect(Directory(jalur('Data/Todo')).existsSync(), isFalse);
      expect(bacaJson(jalur('state.json'))['skemaWorkspace'], 2);
      expect(s.blocks, isEmpty);
    });

    test(
      'M8 state.json yang bukan JSON disalin ke arsip, aplikasi mulai kosong',
      () async {
        const rusak = '{"tanggal": "2026-10-05", "blocks": [';
        File(jalur('state.json')).writeAsStringSync(rusak);
        final s = await Store.load();
        expect(s.blocks, isEmpty);
        expect(s.skemaWorkspace, 2);
        final a = arsip().single.path;
        expect(
          File('$a/state-rusak.json').readAsStringSync(),
          rusak,
          reason: 'state.json rusak tak diselamatkan sebelum mulai kosong',
        );
        expect(
          File('$a/README.txt').readAsStringSync(),
          contains('state-rusak.json'),
        );
        expect(
          File(jalur('state.json')).readAsStringSync(),
          rusak,
          reason: 'memuat saja sudah menimpa berkas rusak',
        );
      },
    );

    test('perbaikan: isi state.json rusak tetap ada di Arsip-lama sesudah '
        'penyimpanan berikutnya menimpanya', () async {
      // 5.8.6 mulai dari keadaan kosong tanpa menyalin apa pun, jadi save
      // berikutnya menghapus satu-satunya jejak isi berkas itu.
      const rusak = '{"tanggal": "2026-10-05", "saldo": 150000, "blocks": [';
      File(jalur('state.json')).writeAsStringSync(rusak);
      final s = await Store.load();
      await Store.save(s);

      final baru = File(jalur('state.json')).readAsStringSync();
      expect(
        baru,
        isNot(rusak),
        reason: 'save tak menimpa berkas rusak; uji ini hampa',
      );
      expect(
        () => jsonDecode(baru),
        returnsNormally,
        reason: 'state.json sesudah save bukan JSON yang sah',
      );
      expect(
        arsip(),
        hasLength(1),
        reason: 'state.json rusak tak diarsipkan sama sekali',
      );
      expect(
        File('${arsip().single.path}/state-rusak.json').readAsBytesSync(),
        utf8.encode(rusak),
        reason: 'isi state.json rusak hilang sesudah save menimpanya',
      );
    });

    testWidgets('M9 layar galat migrasi: Coba lagi memuat ulang, berhasil '
        'sesudah sebabnya hilang', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      C.pakai(skalaHuruf: 1.45);
      addTearDown(() => C.pakai(skalaHuruf: 1.0));

      late List<int> raw;
      MigrasiGagal? galat;
      await tester.runAsync(() async {
        raw = pasangLama();
        File(jalur('Data/Todo')).writeAsStringSync('sumbat');
        try {
          await Store.load();
        } on MigrasiGagal catch (e) {
          galat = e;
        }
      });
      expect(galat, isNotNull, reason: 'migrasi yang gagal tak dilaporkan');

      AppState? lanjut;
      await tester.pumpWidget(
        GalatMigrasiApp(galat: galat!, lanjut: (s) async => lanjut = s),
      );
      await tester.pump();
      expect(
        find.text('Pembaruan data Workspace belum berhasil'),
        findsOneWidget,
      );
      expect(find.textContaining('Data lama tidak diubah.'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'layar galat meluber di 1.45',
      );

      /// Tekan Coba lagi, lalu tunggu [selesai] (berkas ditulis sungguhan,
      /// dengan flush, jadi lamanya tak bisa ditebak) paling lama 15 detik.
      Future<void> cobaLagi(bool Function() selesai) async {
        await tester.ensureVisible(find.text('Coba lagi'));
        await tester.pump();
        await tester.runAsync(() async {
          await tester.tap(find.text('Coba lagi'));
          for (var i = 0; i < 75 && !selesai(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
        });
        await tester.pump();
      }

      // Masih gagal: tetap di layar ini, tak ada yang disimpan. Percobaan
      // yang gagal meninggalkan folder arsip kedua; itu tandanya selesai.
      await cobaLagi(() => arsip().length >= 2);
      expect(arsip(), hasLength(2), reason: 'Coba lagi tak memuat ulang');
      expect(lanjut, isNull);
      // Daftar malas: judulnya bisa sudah tergulir keluar saat tombol
      // dijangkau di skala huruf 1,45. Digulir balik ke atas dulu.
      await tester.scrollUntilVisible(
        find.text('Pembaruan data Workspace belum berhasil'),
        -200,
      );
      expect(
        find.text('Pembaruan data Workspace belum berhasil'),
        findsOneWidget,
      );
      expect(
        await tester.runAsync(() => File(jalur('state.json')).readAsBytes()),
        raw,
        reason: 'Coba lagi yang gagal menyimpan sesuatu',
      );

      // Sebabnya dibuang: berhasil dan diteruskan ke aplikasi.
      await tester.runAsync(() async => File(jalur('Data/Todo')).deleteSync());
      await cobaLagi(() => lanjut != null);
      expect(
        lanjut?.skemaWorkspace,
        2,
        reason: 'Coba lagi tak meneruskan ke aplikasi',
      );
      expect(lanjut!.todo.keys, containsAll(['t1', 't2', 't3', 't4']));
      expect(tester.takeException(), isNull);
    });
  });

  // ══ Workspace v2 tahap 2: layar Workspace, Riwayat, Impor, Next Day ═════
  //
  // ID di awal nama uji = ID di rencana uji rancangan (bagian 15). Uji widget
  // MENEKAN tombolnya. Ketukan yang memicu penyimpanan dijalankan di dalam
  // runAsync, karena I/O yang lahir di zona fake-async menggantung selamanya.



  // ══ Workspace v2, tahap 3: History, Statistik, Koleksi, Kalender, Backup ═




  // ══ perbaikan temuan tinjauan rilis 6.6.2 ═══════════════════════════════


  // ══ Rilis 7, tahap 1: B1 ubah jenis, B2 pindah task, B3 urutan dan semat ═
  //
  // Keputusan terkunci: keputusan-rilis-7.md. Rancangan: RANCANGAN-RILIS-7.md
  // bagian 2, 3, dan 4. Yang bertanda (S) dibuktikan dengan sabotase: satu
  // baris sumber dirusak sementara, ujinya harus merah dengan pesan jelas,
  // lalu sumber dipulihkan byte demi byte.




  // ══ Rilis 7 tahap 2: Reset di Settings ═══════════════════════════════════

  group('Rilis 7: Reset (Financial, Workspace, Catatan)', () {
    final saat = DateTime(2026, 10, 5, 9, 30, 15);
    const cap = '2026-10-05 09.30.15';

    tearDown(() {
      C.pakai(skalaHuruf: 1.0);
    });

    void layar(
      WidgetTester tester, {
      double lebar = 1080,
      double tinggi = 2400,
      double dpr = 3,
    }) {
      tester.view.physicalSize = Size(lebar, tinggi);
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    Future<void> jeda(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    /// Ketuk di dalam runAsync: yang dipicunya menulis dan memindahkan berkas.
    Future<void> ketukNyata(
      WidgetTester tester,
      Finder f, {
      int tungguMs = 900,
    }) async {
      await tester.ensureVisible(f);
      await jeda(tester);
      await tester.runAsync(() async {
        await tester.tap(f);
        await tester.pump();
        await Future<void>.delayed(Duration(milliseconds: tungguMs));
      });
      await jeda(tester);
    }

    Finder kunci(String k) => find.byKey(ValueKey(k));

    String jalur(String rel) => '${tmp.path}/$rel';

    /// Semua berkas di bawah [rel] (relatif ke folder data uji), jalur
    /// relatif terhadap [rel] dipetakan ke isinya. Kosong bila tak ada.
    Map<String, List<int>> isiFolder(String rel) {
      final d = Directory(jalur(rel));
      final out = <String, List<int>>{};
      if (!d.existsSync()) return out;
      for (final e in d.listSync(recursive: true)) {
        if (e is! File) continue;
        final dalam = e.path
            .substring(d.path.length)
            .replaceAll(String.fromCharCode(92), '/');
        out[dalam] = e.readAsBytesSync();
      }
      return out;
    }

    List<String> namaIsi(Directory d) =>
        d.listSync().map((e) => e.path.split(RegExp(r'[\\/]')).last).toList()
          ..sort();

    /// Isi disk yang bukan milik satu jenis: tiap jenis punya folder sendiri.
    Map<String, Map<String, List<int>>> diskLain() => {
      'Todo': isiFolder('Data/Todo'),
      'Catatan': isiFolder('Data/Catatan'),
      'snapshot': isiFolder('Data/2026'),
    };

    /// State dibagi per jenis, masing-masing sebagai teks JSON supaya dua
    /// keadaan bisa dibandingkan persis.
    Map<String, String> bagian(AppState s) => {
      'workspace': jsonEncode({
        'blocks': [
          for (final b in s.blocks)
            if (b.type == BlockType.todo) b.toJson(),
        ],
        'isi': {
          for (final e in s.todo.entries)
            e.key: [e.value.belumJson(), e.value.selesaiJson()],
        },
      }),
      'catatan': jsonEncode([for (final c in s.catatan) c.toJson()]),
      'settings': jsonEncode(s.settings.toJson()),
      'lain': jsonEncode({'tanggal': s.tanggal, 'skema': s.skemaWorkspace}),
    };

    /// State dengan kedua jenis terisi, plus hari beku dan snapshot. Disimpan
    /// ke folder uji.
    Future<AppState> isiSemua({bool simpan = true}) async {
      final s = _stateTodo(_senin, ['rumah', 'kampus']);
      final rumah = s.todo['rumah']!;
      final cuci = tambahTask(
        rumah,
        teks: 'Cuci baju',
        jenis: JenisTask.once,
        hariPdr: _senin,
        kini: _ms(2026, 10, 5, 8),
      );
      tambahTask(
        rumah,
        teks: 'Piket',
        jenis: JenisTask.once,
        hariPdr: _senin,
        kini: _ms(2026, 10, 5, 8),
      );
      centang(rumah, cuci.id, hariPdr: _senin, at: _ms(2026, 10, 5, 9));
      tambahTask(
        s.todo['kampus']!,
        teks: 'Kumpul tugas',
        jenis: JenisTask.once,
        hariPdr: _senin,
        kini: _ms(2026, 10, 5, 8),
      );

      final c = Catatan(
        judul: 'Kalkulus',
        isi: 'turunan parsial',
        ubahAt: _ms(2026, 10, 1),
      );
      s.catatan.add(c);
      await Store.tulisCatatanTxt(c);
      final rek =
          '${await Store.folderCatatan(c.tajuk)}/2026-10-01 09.00.00.m4a';
      File(rek).writeAsBytesSync(List.filled(2000, 7));
      c.rekaman.add(
        Rekaman(nama: '2026-10-01 09.00.00', berkas: rek, durasiMs: 1000),
      );

      final snap = await Store.snapshotFile(_jumat);
      snap.writeAsStringSync(jsonEncode({'tanggal': _jumat, 'blocks': []}));
      if (simpan) await Store.save(s);
      return s;
    }

    /// Jawab pertanyaan "sedang merekam?" dari sisi native.
    void rekamanBerjalan(bool jalan) {
      TestWidgetsFlutterBinding.ensureInitialized();
      const kanal = MethodChannel('workspace/native');
      final pesan =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      pesan.setMockMethodCallHandler(
        kanal,
        (c) async => c.method == 'rekamJalan' ? jalan : null,
      );
      addTearDown(() => pesan.setMockMethodCallHandler(kanal, null));
    }

    Directory arsip(String nama) => Directory(jalur('Data/Arsip-lama/$nama'));

    // ─── dialog konfirmasi ───

    Future<List<bool?>> pasangPembuka(WidgetTester tester, JenisReset j) async {
      final hasil = <bool?>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const ValueKey('buka-dialog'),
                  onPressed: () async =>
                      hasil.add(await konfirmasiReset(ctx, j)),
                  child: const Text('buka'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(kunci('buka-dialog'));
      await jeda(tester);
      return hasil;
    }

    bool konfirmasiAktif(WidgetTester tester) =>
        tester.widget<TextButton>(kunci('konfirmasi-reset')).onPressed != null;

    testWidgets('RS-1 (S14) Reset di dialog aktif HANYA untuk kata RESET '
        'persis: besar-kecil dan spasi dihitung', (tester) async {
      layar(tester);
      final hasil = await pasangPembuka(tester, JenisReset.workspace);

      expect(kunci('dialog-reset'), findsOneWidget);
      expect(
        konfirmasiAktif(tester),
        isFalse,
        reason: 'Reset aktif sebelum mengetik apa pun',
      );
      for (final salah in [
        'reset',
        'Reset',
        'RESET ',
        ' RESET',
        'RESE',
        'RESETT',
        'R E S E T',
        '',
      ]) {
        await tester.enterText(kunci('isian-reset'), salah);
        await tester.pump();
        expect(
          konfirmasiAktif(tester),
          isFalse,
          reason:
              '"$salah" mengaktifkan Reset: kata yang hampir benar tak '
              'boleh memindahkan seluruh satu jenis data',
        );
      }
      // Menekan tombol yang mati tidak menutup dialog.
      await tester.tap(kunci('konfirmasi-reset'), warnIfMissed: false);
      await jeda(tester);
      expect(kunci('dialog-reset'), findsOneWidget);
      expect(hasil, isEmpty);

      await tester.enterText(kunci('isian-reset'), 'RESET');
      await tester.pump();
      expect(konfirmasiAktif(tester), isTrue, reason: 'RESET tak diterima');
      await tester.tap(kunci('konfirmasi-reset'));
      await jeda(tester);
      expect(kunci('dialog-reset'), findsNothing);
      expect(hasil, [true]);
    });

    testWidgets('RS-1b Batal menjawab false walau RESET sudah diketik, dan '
        'isi dialog menyebut akibat serta arsipnya', (tester) async {
      layar(tester);
      for (final j in JenisReset.values) {
        final hasil = await pasangPembuka(tester, j);
        expect(find.text('Reset ${j.label}?'), findsOneWidget);
        expect(find.text(j.akibat), findsOneWidget);
        expect(
          find.textContaining('Data/Arsip-lama/<waktu>-reset-${j.kode}'),
          findsOneWidget,
        );
        expect(find.text('Ketik RESET untuk melanjutkan.'), findsOneWidget);
        await tester.enterText(kunci('isian-reset'), 'RESET');
        await tester.pump();
        await tester.tap(kunci('batal-reset'));
        await jeda(tester);
        expect(hasil, [false], reason: 'Batal dihitung sebagai ya (${j.kode})');
        expect(kunci('dialog-reset'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    // ─── Reset Financial ───

    // ─── Reset Workspace ───

    test('RS-3 Reset Workspace: semua To Do Block pergi, Data/Todo pindah utuh '
        'ke arsip, hari beku dan personalisasi utuh', () async {
      final s = await isiSemua();
      s.settings.personal = Personal.toJson();
      await Store.save(s);
      final sebelum = bagian(s);
      final disk = diskLain();
      final todoSebelum = isiFolder('Data/Todo');
      expect(
        todoSebelum.keys.where((k) => k.endsWith('belum.json')).length,
        2,
        reason: 'bahan uji: dua block harus punya berkas',
      );
      final stateSebelum = File(jalur('state.json')).readAsBytesSync();

      final h = await Store.reset(s, JenisReset.workspace, kini: saat);

      expect(h.lengkap, isTrue);
      expect(h.namaFolderArsip, '$cap-reset-workspace');
      final a = arsip(h.namaFolderArsip);
      expect(namaIsi(a), [
        'README.txt',
        'Todo',
        'blocks-lama.json',
        'state-sebelum-reset.json',
      ]);
      expect(
        File('${a.path}/state-sebelum-reset.json').readAsBytesSync(),
        stateSebelum,
      );
      expect(
        Directory(jalur('Data/Todo')).existsSync(),
        isFalse,
        reason: 'Data/Todo masih di tempat semula',
      );
      expect(
        isiFolder('Data/Arsip-lama/${h.namaFolderArsip}/Todo'),
        todoSebelum,
        reason: 'isi folder Todo di arsip tidak sama dengan aslinya',
      );
      final lama =
          jsonDecode(File('${a.path}/blocks-lama.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(lama['format'], 'pdr-reset-workspace');
      expect(
        [for (final b in lama['blocks'] as List) (b as Map)['id']],
        ['rumah', 'kampus'],
      );

      expect(s.blocks.where((b) => b.type == BlockType.todo), isEmpty);
      expect(s.todo, isEmpty);
      expect(s.todoAktif, isEmpty);
      expect(s.settings.personal, Personal.toJson());

      final sesudah = bagian(s);
      expect(sesudah['workspace'], isNot(sebelum['workspace']));
      for (final k in ['catatan', 'lain']) {
        expect(sesudah[k], sebelum[k], reason: 'Reset Workspace mengubah $k');
      }
      final diskSesudah = diskLain();
      expect(diskSesudah['Catatan'], disk['Catatan']);
      expect(diskSesudah['snapshot'], disk['snapshot']);

      final m = await Store.load();
      expect(m.blocks.where((b) => b.type == BlockType.todo), isEmpty);
      expect(m.todo, isEmpty);
    });


    // ─── Reset Catatan ───

    test('RS-4 Reset Catatan: daftar kosong, Data/Catatan pindah utuh ke '
        'arsip', () async {
      final s = await isiSemua();
      final sebelum = bagian(s);
      final disk = diskLain();
      final catatanSebelum = isiFolder('Data/Catatan');
      expect(catatanSebelum.length, 2, reason: 'bahan uji: catatan.txt + m4a');

      final h = await Store.reset(s, JenisReset.catatan, kini: saat);

      expect(h.lengkap, isTrue);
      expect(h.namaFolderArsip, '$cap-reset-catatan');
      final a = arsip(h.namaFolderArsip);
      expect(namaIsi(a), [
        'Catatan',
        'README.txt',
        'catatan-lama.json',
        'state-sebelum-reset.json',
      ]);
      expect(Directory(jalur('Data/Catatan')).existsSync(), isFalse);
      expect(
        isiFolder('Data/Arsip-lama/${h.namaFolderArsip}/Catatan'),
        catatanSebelum,
        reason: 'rekaman atau catatan.txt tidak ikut pindah utuh',
      );
      final lama =
          jsonDecode(File('${a.path}/catatan-lama.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(lama['format'], 'pdr-reset-catatan');
      final c = (lama['catatan'] as List).single as Map;
      expect(c['judul'], 'Kalkulus');
      expect(c['isi'], 'turunan parsial');
      expect((c['rekaman'] as List).length, 1);

      expect(s.catatan, isEmpty);
      final sesudah = bagian(s);
      expect(sesudah['catatan'], isNot(sebelum['catatan']));
      for (final k in ['workspace', 'settings', 'lain']) {
        expect(sesudah[k], sebelum[k], reason: 'Reset Catatan mengubah $k');
      }
      final diskSesudah = diskLain();
      expect(diskSesudah['Todo'], disk['Todo']);
      expect(diskSesudah['snapshot'], disk['snapshot']);
      expect((await Store.load()).catatan, isEmpty);
    });

    test('RS-4b Reset Catatan ditolak selagi merekam, tanpa menyentuh apa '
        'pun; dua jenis lain tidak ikut ditolak', () async {
      final s = await isiSemua();
      final sebelum = bagian(s);
      final disk = diskLain();
      final stateSebelum = File(jalur('state.json')).readAsBytesSync();
      rekamanBerjalan(true);

      await expectLater(
        Store.reset(s, JenisReset.catatan, kini: saat),
        throwsA(
          isA<ResetDitolak>().having(
            (e) => e.pesan,
            'pesan',
            'Hentikan rekaman yang sedang berjalan dulu.',
          ),
        ),
      );
      expect(bagian(s), sebelum);
      expect(File(jalur('state.json')).readAsBytesSync(), stateSebelum);
      expect(diskLain(), disk);
      expect(
        Directory(jalur('Data/Arsip-lama')).existsSync(),
        isFalse,
        reason: 'arsip dibuat padahal resetnya ditolak',
      );

      final w = await Store.reset(s, JenisReset.workspace, kini: saat);
      expect(w.lengkap, isTrue);
    });

    // ─── isolasi, arsip, kegagalan ───

    for (final j in JenisReset.values) {
      test('RS-5 (S15) isolasi: Reset ${j.label} hanya mengubah jenisnya, di '
          'memori maupun di disk', () async {
        final s = await isiSemua();
        final sebelum = bagian(s);
        final disk = diskLain();

        await Store.reset(s, j, kini: saat);

        final sesudah = bagian(s);
        for (final k in ['workspace', 'catatan']) {
          if (k == j.kode) {
            expect(
              sesudah[k],
              isNot(sebelum[k]),
              reason: 'Reset ${j.label} tidak mengubah jenisnya sendiri',
            );
          } else {
            expect(
              sesudah[k],
              sebelum[k],
              reason: 'Reset ${j.label} ikut mengubah $k',
            );
          }
        }
        for (final k in ['settings', 'lain']) {
          expect(
            sesudah[k],
            sebelum[k],
            reason: 'Reset ${j.label} mengubah $k',
          );
        }
        final diskSesudah = diskLain();
        expect(diskSesudah['snapshot'], disk['snapshot']);
        expect(
          diskSesudah['Todo'],
          j == JenisReset.workspace ? isEmpty : disk['Todo'],
          reason: 'Reset ${j.label} menyentuh Data/Todo',
        );
        expect(
          diskSesudah['Catatan'],
          j == JenisReset.catatan ? isEmpty : disk['Catatan'],
          reason: 'Reset ${j.label} menyentuh Data/Catatan',
        );

        // Yang tertulis di state.json sama dengan yang di memori.
        final m = await Store.load();
        final dimuat = bagian(m);
        for (final k in ['catatan', 'settings', 'lain']) {
          expect(dimuat[k], sesudah[k], reason: 'state.json bagian $k beda');
        }
      });
    }

    test('RS-6 dua Reset dalam detik yang sama: folder berbeda; Reset yang '
        'sama dua kali tak menimpa yang pertama', () async {
      final s = await isiSemua();
      final a = await Store.reset(s, JenisReset.workspace, kini: saat);
      final b = await Store.reset(s, JenisReset.catatan, kini: saat);
      expect(a.namaFolderArsip, '$cap-reset-workspace');
      expect(b.namaFolderArsip, '$cap-reset-catatan');

      s.blocks.add(Block(id: 'susulan', type: BlockType.todo, name: 'Susulan'));
      s.todo['susulan'] = IsiTodo.kosong('susulan')..kotor = true;
      final c = await Store.reset(s, JenisReset.workspace, kini: saat);
      expect(c.namaFolderArsip, '$cap-reset-workspace (2)');
      expect(
        File(
          '${arsip(a.namaFolderArsip).path}/blocks-lama.json',
        ).readAsStringSync(),
        contains('Block rumah'),
        reason: 'arsip pertama tertimpa',
      );
      final kedua = File(
        '${arsip(c.namaFolderArsip).path}/blocks-lama.json',
      ).readAsStringSync();
      expect(kedua, contains('Susulan'));
      expect(kedua, isNot(contains('Block rumah')));
      expect(
        namaIsi(Directory(jalur('Data/Arsip-lama'))).length,
        3,
        reason: 'jumlah folder arsip',
      );
    });

    test('RS-7 (S10) arsip tak bisa ditulis: Reset melempar dan TIDAK ada '
        'yang berubah, di memori maupun di disk', () async {
      final s = await isiSemua();
      File(jalur('Data/Arsip-lama')).writeAsStringSync('bukan folder');
      final sebelum = bagian(s);
      final disk = diskLain();
      final stateSebelum = File(jalur('state.json')).readAsBytesSync();

      for (final j in JenisReset.values) {
        await expectLater(
          Store.reset(s, j, kini: saat),
          throwsA(isA<FileSystemException>()),
          reason: 'Reset ${j.label} jalan walau arsipnya tak bisa ditulis',
        );
        expect(bagian(s), sebelum, reason: 'memori berubah (${j.label})');
        expect(
          File(jalur('state.json')).readAsBytesSync(),
          stateSebelum,
          reason: 'state.json berubah (${j.label})',
        );
      }
      expect(diskLain(), disk);
    });

    test('RS-8 (S-simpan) state.json gagal ditulis: galat dilempar, memori '
        'dikembalikan, folder datanya belum dipindah', () async {
      final s = await isiSemua();
      final sebelum = bagian(s);
      final disk = diskLain();
      final stateSebelum = File(jalur('state.json')).readAsBytesSync();
      // Berkas sementara state.json diganti folder: penulisan pasti gagal.
      Directory(jalur('state.json.tmp')).createSync();

      for (final j in JenisReset.values) {
        await expectLater(
          Store.reset(s, j, kini: saat),
          throwsA(isA<FileSystemException>()),
          reason: 'Reset ${j.label} berhasil padahal state.json tak tertulis',
        );
        expect(
          bagian(s),
          sebelum,
          reason: 'memori tidak dikembalikan (${j.label})',
        );
        expect(File(jalur('state.json')).readAsBytesSync(), stateSebelum);
      }
      expect(diskLain(), disk, reason: 'folder data dipindah sebelum waktunya');
    });

    test('RS-9 (S-pindah) folder datanya gagal dipindah: lengkap false, state '
        'tetap bersih, folder asal utuh, tak ada yang dihapus', () async {
      for (final j in [JenisReset.workspace, JenisReset.catatan]) {
        Store.lupakanFolder();
        tmp.listSync().forEach((e) => e.deleteSync(recursive: true));
        final s = await isiSemua();
        final disk = diskLain();
        Store.pindahFolderReset = (dari, ke) async =>
            throw FileSystemException('terkunci', dari.path);

        final h = await Store.reset(s, j, kini: saat);

        expect(h.lengkap, isFalse, reason: 'kegagalan pindah tak dilaporkan');
        expect(h.namaFolderArsip, '$cap-reset-${j.kode}');
        final a = arsip(h.namaFolderArsip);
        expect(
          namaIsi(a),
          contains('state-sebelum-reset.json'),
          reason: 'arsip state tak ada',
        );
        expect(
          namaIsi(a),
          isNot(contains(j == JenisReset.workspace ? 'Todo' : 'Catatan')),
        );
        expect(
          diskLain(),
          disk,
          reason: 'folder data berubah padahal tak jadi dipindah',
        );
        if (j == JenisReset.workspace) {
          expect(s.todoAktif, isEmpty);
        } else {
          expect(s.catatan, isEmpty);
        }
        expect(
          File('${a.path}/README.txt').readAsStringSync(),
          contains('masih di Data/'),
        );
      }
    });

    test(
      'RS-10 belum pernah menyimpan: salinan state diambil dari memori',
      () async {
        final s = Store.bawaan()..settings.rotasiDetik = 5;
        expect(File(jalur('state.json')).existsSync(), isFalse);

        final h = await Store.reset(s, JenisReset.workspace, kini: saat);

        final salinan =
            jsonDecode(
                  File(
                    '${arsip(h.namaFolderArsip).path}/state-sebelum-reset.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>;
        expect((salinan['settings'] as Map)['rotasiDetik'], 5);
      },
    );

    test('RS-11 pemulihan cadangan belum dimuat: Reset ditolak dan state '
        'hasil pemulihan tidak tertimpa', () async {
      final personalAsli = Personal.toJson();
      addTearDown(() => Personal.fromJson(personalAsli));
      final a = _stateTodo(_senin, ['a1'])..settings.rotasiDetik = 111;
      await Store.save(a);
      await Store.pulihkanCadangan({
        'format': 'daily-workspace-backup',
        'versi': 2,
        'dibuat': '2026-10-05T10:00:00.000',
        'state': (_stateTodo(_senin, [
          'b1',
        ])..settings.rotasiDetik = 999).toJson(),
        'todo': <String, dynamic>{},
        'snapshot': <String, dynamic>{},
      });
      final pulih = File(jalur('state.json')).readAsBytesSync();

      for (final j in JenisReset.values) {
        await expectLater(
          Store.reset(a, j, kini: saat),
          throwsA(isA<SimpanDitolak>()),
          reason: 'Reset ${j.label} jalan selagi state di memori basi',
        );
      }
      expect(File(jalur('state.json')).readAsBytesSync(), pulih);
      expect(a.settings.rotasiDetik, 111, reason: 'memori disentuh');
      final dibuat = Directory(jalur('Data/Arsip-lama')).existsSync()
          ? namaIsi(Directory(jalur('Data/Arsip-lama')))
          : <String>[];
      expect(
        dibuat.where((n) => n.contains('-reset-')),
        isEmpty,
        reason: 'folder arsip Reset dibuat padahal ditolak',
      );
    });

    // ─── layar Settings ───

    Future<void> pasangSettings(WidgetTester tester, AppState s) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            home: SettingsScreen(state: s),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
    }

    // ─── Bersihkan file lama ───

    test('BF-1 Bersihkan file lama: hanya file harian lama dan Arsip-lama '
        'hilang; Todo, Catatan, dan state.json utuh', () async {
      await isiSemua();
      File(jalur('Data/Arsip-lama/x/README.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('arsip');
      final todo = isiFolder('Data/Todo');
      final catatan = isiFolder('Data/Catatan');
      final state = File(jalur('state.json')).readAsBytesSync();

      final r = await Store.hitungFileLama();
      expect((r.file, r.gagal), (2, 0), reason: 'snapshot + README arsip');
      expect(r.byte, greaterThan(0));
      expect(
        File(jalur('Data/Arsip-lama/x/README.txt')).existsSync(),
        isTrue,
        reason: 'menghitung ikut menghapus',
      );

      final h = await Store.bersihkanFileLama();
      expect((h.file, h.byte, h.gagal), (r.file, r.byte, 0));
      expect(Directory(jalur('Data/Arsip-lama')).existsSync(), isFalse);
      expect(Directory(jalur('Data/2026')).existsSync(), isFalse);
      expect(isiFolder('Data/Todo'), todo, reason: 'Data/Todo tersentuh');
      expect(isiFolder('Data/Catatan'), catatan, reason: 'Catatan tersentuh');
      expect(File(jalur('state.json')).readAsBytesSync(), state);

      expect((await Store.hitungFileLama()).kosong, isTrue);
      expect(
        (await Store.bersihkanFileLama()).file,
        0,
        reason: 'pembersihan kedua menemukan sesuatu',
      );
    });

    Future<void> keBagianBersih(WidgetTester tester) async {
      final daftar = cariDaftarTerpanjang(tester);
      expect(daftar, isNotNull);
      daftar!.position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('FILE LAMA'),
        300,
        scrollable: find.byWidget(daftar.widget),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('BF-2 Settings: kosong dijelaskan; ada isinya ditanya dulu, '
        'Batal tak menghapus, RESET menghapus', (tester) async {
      layar(tester);
      final s = Store.bawaan();
      await pasangSettings(tester, s);
      await keBagianBersih(tester);

      // Tidak ada apa-apa: dijelaskan, tanpa dialog.
      await ketukNyata(tester, kunci('bersih-lama'), tungguMs: 400);
      expect(kunci('dialog-reset'), findsNothing);
      var banner = tester.widget<Pesan>(kunci('banner-reset'));
      expect(banner.teks, 'Tidak ada file lama untuk dibersihkan.');
      expect(banner.warna, C.hijau);

      // Ada isinya: ditanya dulu, dengan jumlahnya.
      File(jalur('Data/Arsip-lama/x/README.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('arsip');
      File(jalur('Data/2026/10/2026-10-02.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');
      await keBagianBersih(tester);
      await ketukNyata(tester, kunci('bersih-lama'), tungguMs: 400);
      expect(find.text('Bersihkan file lama?'), findsOneWidget);
      expect(find.textContaining('2 file'), findsOneWidget);
      expect(find.textContaining('PERMANEN'), findsOneWidget);
      expect(
        tester.widget<TextButton>(kunci('konfirmasi-reset')).onPressed,
        isNull,
        reason: 'Hapus aktif sebelum RESET diketik',
      );

      // Batal: tak ada yang hilang, tak ada kabar.
      await ketukNyata(tester, kunci('batal-reset'), tungguMs: 100);
      expect(kunci('dialog-reset'), findsNothing);
      expect(kunci('banner-reset'), findsNothing);
      expect(
        File(jalur('Data/Arsip-lama/x/README.txt')).existsSync(),
        isTrue,
        reason: 'Batal tetap menghapus',
      );

      // RESET: terhapus, dengan kabar jumlahnya.
      await keBagianBersih(tester);
      await ketukNyata(tester, kunci('bersih-lama'), tungguMs: 400);
      await tester.enterText(kunci('isian-reset'), 'RESET');
      await tester.pump();
      await ketukNyata(tester, kunci('konfirmasi-reset'), tungguMs: 1200);
      banner = tester.widget<Pesan>(kunci('banner-reset'));
      expect(banner.teks, startsWith('File lama dibersihkan: 2 file ('));
      expect(banner.warna, C.hijau);
      expect(Directory(jalur('Data/Arsip-lama')).existsSync(), isFalse);
      expect(Directory(jalur('Data/2026')).existsSync(), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('BF-3 skala huruf 1.45: bagian File lama dan dialognya '
        'tidak meluber di 360 dp', (tester) async {
      layar(tester);
      C.pakai(skalaHuruf: 1.45);
      File(jalur('Data/Arsip-lama/x/README.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('arsip');
      await pasangSettings(tester, Store.bawaan());
      await keBagianBersih(tester);
      expect(tester.takeException(), isNull, reason: 'bagian meluber');
      await ketukNyata(tester, kunci('bersih-lama'), tungguMs: 400);
      await tester.enterText(kunci('isian-reset'), 'RES');
      await jeda(tester);
      expect(find.text('Bersihkan file lama?'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'dialog meluber');
    });



    test('RS-17 sumber: berkas baru tanpa tanda pisah panjang, tanpa maxLines '
        'dan ellipsis, tanpa kata SnackBar di teks; FAQ menjangkau Reset', () {
      for (final f in [
        'lib/widgets/dialog_reset.dart',
        'lib/arsip_data.dart',
      ]) {
        final isi = File(f).readAsStringSync();
        expect(
          isi.contains(String.fromCharCode(0x2014)),
          isFalse,
          reason: '$f: em dash',
        );
        expect(
          isi.contains(String.fromCharCode(0x2013)),
          isFalse,
          reason: '$f: en dash',
        );
        expect(isi.contains('maxLines:'), isFalse, reason: '$f: maxLines');
        expect(
          isi.contains('TextOverflow.ellipsis'),
          isFalse,
          reason: '$f: ellipsis',
        );
        expect(isi.contains('SnackBar'), isFalse, reason: '$f: SnackBar');
      }
      final settings = File('lib/screens/settings.dart').readAsStringSync();
      expect(settings, contains("TautanFaq('reset-data')"));
      expect(settings, contains("Seksi('Reset data')"));
      final faq = kFaq.firstWhere((e) => e.id == 'reset-data');
      expect(faq.kategori, 'Data');
      expect(faq.tanya, 'Apa yang terjadi saat saya menekan Reset?');
      for (final kata in ['RESET', 'state-sebelum-reset.json']) {
        expect(faq.jawab, contains(kata));
      }
    });
  });

  // ══ Rilis 7 tahap 2: perbaikan Catatan, folder hilang ════════════════════

  group('Rilis 7: catatan folder hilang', () {
    final kini = DateTime(2026, 10, 5, 12);
    final lama = kini.subtract(const Duration(hours: 2)).millisecondsSinceEpoch;

    void layar(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    Future<void> jeda(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    String jalur(String rel) => '${tmp.path}/$rel';

    Catatan buat(String judul, {String isi = 'isi catatan', int? ubah}) =>
        Catatan(judul: judul, isi: isi, ubahAt: ubah ?? lama);

    /// Simpan lalu MUAT: yang dikembalikan state yang sehat, seperti sesudah
    /// aplikasi dibuka. Folder tiap blok berisi catatan.txt (bila ada isi).
    Future<AppState> siapkan(List<Catatan> daftar) async {
      final s = Store.bawaan();
      for (final c in daftar) {
        s.catatan.add(c);
        await Store.tulisCatatanTxt(c);
      }
      await Store.save(s);
      return Store.load();
    }

    Future<void> hapusFolder(String judul) async =>
        Directory(await Store.folderCatatan(judul)).deleteSync(recursive: true);

    List<Directory> semuaArsip() {
      final d = Directory(jalur('Data/Arsip-lama'));
      if (!d.existsSync()) return [];
      return d.listSync().whereType<Directory>().toList();
    }

    Map<String, dynamic> isiArsip(Directory d) =>
        jsonDecode(File('${d.path}/catatan-hilang.json').readAsStringSync())
            as Map<String, dynamic>;

    List<String> judulDiState() => [
      for (final c in AppState.fromJson(
        jsonDecode(File(jalur('state.json')).readAsStringSync())
            as Map<String, dynamic>,
      ).catatan)
        c.judul,
    ];

    test('CH-1 folder blok dihapus: blok keluar dari aplikasi, isi LENGKAP '
        'masuk arsip, state.json tak lagi memuatnya', () async {
      final m = await siapkan([
        buat('Kalkulus', isi: 'turunan parsial\nbab 3'),
      ]);
      expect(Store.penyimpananSehat, isTrue);
      await hapusFolder('Kalkulus');

      final n = await Store.sapuCatatanHilang(m, kini: kini);

      expect(n, 1);
      expect(m.catatan, isEmpty);
      final arsip = semuaArsip();
      expect(arsip.length, 1);
      final j = isiArsip(arsip.single);
      expect(j['format'], 'pdr-catatan-hilang');
      expect(j['alasan'], 'folder tidak ada');
      final c = (j['catatan'] as List).single as Map;
      expect(c['judul'], 'Kalkulus');
      expect(c['isi'], 'turunan parsial\nbab 3');
      expect(
        (j['folderDicari'] as Map).values.single,
        contains(await Store.folderCatatan('Kalkulus')),
        reason: 'folder yang diperiksa tak tercatat',
      );
      expect(
        File('${arsip.single.path}/README.txt').readAsStringSync(),
        allOf(contains('catatan-hilang.json'), contains('folderDicari')),
      );
      expect(judulDiState(), isEmpty, reason: 'state.json masih memuat blok');
    });

    test('CH-2 folder utuh tak tersentuh: satu blok hilang, satu utuh, hanya '
        'satu yang keluar', () async {
      final m = await siapkan([buat('Fisika Dasar'), buat('Kalkulus')]);
      await hapusFolder('Kalkulus');

      expect(await Store.sapuCatatanHilang(m, kini: kini), 1);

      expect(m.catatan.map((c) => c.judul), ['Fisika Dasar']);
      expect(
        File(
          '${await Store.folderCatatan('Fisika Dasar')}/catatan.txt',
        ).existsSync(),
        isTrue,
      );
      expect(judulDiState(), ['Fisika Dasar']);
      final arsip = semuaArsip().single;
      expect(
        [
          for (final c in isiArsip(arsip)['catatan'] as List)
            (c as Map)['judul'],
        ],
        ['Kalkulus'],
        reason: 'blok utuh ikut masuk arsip',
      );
    });

    test('CH-3 seluruh Data/Catatan hilang (Data masih ada): semua blok yang '
        'mengharapkan folder keluar, beserta yang punya rekaman', () async {
      final a = buat('Fisika Dasar');
      final b = buat('Kalkulus');
      final folderB = await Store.folderCatatan('Kalkulus');
      Directory(folderB).createSync(recursive: true);
      final rek = '$folderB/2026-10-01 09.00.00.m4a';
      File(rek).writeAsBytesSync([1, 2, 3]);
      b.rekaman.add(
        Rekaman(nama: '2026-10-01 09.00.00', berkas: rek, durasiMs: 1000),
      );
      final m = await siapkan([a, b]);
      // Data tetap ada karena hari beku disimpan di sana.
      (await Store.snapshotFile(_jumat)).writeAsStringSync('{}');
      Directory(jalur('Data/Catatan')).deleteSync(recursive: true);
      expect(Directory(jalur('Data')).existsSync(), isTrue);

      expect(await Store.sapuCatatanHilang(m, kini: kini), 2);

      expect(m.catatan, isEmpty);
      final j = isiArsip(semuaArsip().single);
      expect(
        [for (final c in j['catatan'] as List) (c as Map)['judul']],
        ['Fisika Dasar', 'Kalkulus'],
      );
      final rekamanDiArsip =
          ((j['catatan'] as List)[1] as Map)['rekaman'] as List;
      expect(rekamanDiArsip.length, 1, reason: 'daftar rekaman tak diarsipkan');
    });

    test(
      'CH-4a (S16) penyimpanan baru (state.json belum ada saat dimuat): '
      'tidak ada yang dibuang walau state.json dan Data ada sekarang',
      () async {
        final s = await Store.load();
        expect(
          Store.penyimpananSehat,
          isFalse,
          reason: 'state kosong dianggap sehat',
        );
        s.catatan.add(buat('Hilang'));
        await Store.save(s);
        Directory(jalur('Data')).createSync(recursive: true);

        expect(await Store.sapuCatatanHilang(s, kini: kini), 0);

        expect(s.catatan.length, 1);
        expect(semuaArsip(), isEmpty);
      },
    );

    test(
      'CH-4b (S16) state.json rusak saat dimuat: tidak ada yang dibuang',
      () async {
        File(jalur('state.json')).writeAsStringSync('bukan json {');
        final s = await Store.load();
        expect(
          Store.penyimpananSehat,
          isFalse,
          reason: 'state rusak dianggap sehat',
        );
        final sebelumArsip = semuaArsip().length;
        s.catatan.add(buat('Hilang'));
        await Store.save(s);
        Directory(jalur('Data')).createSync(recursive: true);

        expect(await Store.sapuCatatanHilang(s, kini: kini), 0);

        expect(s.catatan.length, 1);
        expect(
          semuaArsip().length,
          sebelumArsip,
          reason: 'sapuan membuat arsip baru di penyimpanan yang tak sehat',
        );
      },
    );

    test(
      'CH-4c folder Data tidak ada: hasil 0 dan Data tidak dibuat',
      () async {
        final m = await siapkan([buat('Kalkulus')]);
        expect(Store.penyimpananSehat, isTrue);
        Directory(jalur('Data')).deleteSync(recursive: true);

        expect(await Store.sapuCatatanHilang(m, kini: kini), 0);

        expect(m.catatan.length, 1);
        expect(
          Directory(jalur('Data')).existsSync(),
          isFalse,
          reason: 'sapuan membuat folder Data sendiri',
        );
      },
    );

    test('CH-4d state.json hilang sesudah dimuat: hasil 0; lupakanFolder '
        'menurunkan penanda sehat', () async {
      final m = await siapkan([buat('Kalkulus')]);
      await hapusFolder('Kalkulus');
      File(jalur('state.json')).deleteSync();

      expect(await Store.sapuCatatanHilang(m, kini: kini), 0);
      expect(m.catatan.length, 1);
      expect(semuaArsip(), isEmpty);

      expect(Store.penyimpananSehat, isTrue);
      Store.lupakanFolder();
      expect(Store.penyimpananSehat, isFalse);
    });

    test('CH-5 (S17) blok yang tidak boleh dikeluarkan: hanya berjudul, baru '
        'ditulis, dan yang sedang direkam', () async {
      final m = await siapkan([
        buat('Judul Saja', isi: ''),
        buat(
          'Baru',
          ubah: kini
              .subtract(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
        ),
        buat('Direkam'),
        buat('Hilang'),
      ]);
      await hapusFolder('Baru');
      await hapusFolder('Direkam');
      await hapusFolder('Hilang');
      final idDirekam = m.catatan.firstWhere((c) => c.judul == 'Direkam').id;
      expect(
        Directory(await Store.folderCatatan('Judul Saja')).existsSync(),
        isFalse,
        reason: 'bahan uji: blok hanya berjudul tak punya folder',
      );

      final n = await Store.sapuCatatanHilang(
        m,
        kini: kini,
        kecualiId: {idDirekam},
      );

      expect(
        m.catatan.map((c) => c.judul),
        ['Judul Saja', 'Baru', 'Direkam'],
        reason: 'yang dikeluarkan bukan hanya "Hilang"',
      );
      expect(n, 1);
    });

    test('CH-5b masa tenggang tepat sepuluh menit: sepuluh menit keluar, '
        'kurang sedetik masih ditahan', () async {
      final tepat = kini.subtract(const Duration(minutes: 10));
      final hampir = tepat.add(const Duration(milliseconds: 1));
      final m = await siapkan([
        buat('Tepat', ubah: tepat.millisecondsSinceEpoch),
        buat('Hampir', ubah: hampir.millisecondsSinceEpoch),
      ]);
      await hapusFolder('Tepat');
      await hapusFolder('Hampir');
      expect(Store.graceCatatanMs, 600000);

      expect(await Store.sapuCatatanHilang(m, kini: kini), 1);

      expect(m.catatan.map((c) => c.judul), ['Hampir']);
    });

    test('CH-6 blok dengan rekaman yang folder judulnya hilang tetapi folder '
        'induk jalur rekaman masih ada: tidak dikeluarkan', () async {
      final folderLama = await Store.folderCatatan('Lama');
      Directory(folderLama).createSync(recursive: true);
      final rek = '$folderLama/2026-10-01 09.00.00.m4a';
      File(rek).writeAsBytesSync([1, 2, 3]);
      final baru = buat('Baru')
        ..rekaman.add(
          Rekaman(nama: '2026-10-01 09.00.00', berkas: rek, durasiMs: 1000),
        );
      final m = await siapkan([buat('Lama'), baru]);
      await hapusFolder('Baru');

      expect(
        await Store.sapuCatatanHilang(m, kini: kini),
        0,
        reason: 'blok dikeluarkan padahal berkas rekamannya masih punya folder',
      );
      expect(m.catatan.length, 2);

      // Folder terakhir yang menampung blok itu ikut hilang: sekarang keluar.
      await hapusFolder('Lama');
      expect(await Store.sapuCatatanHilang(m, kini: kini), 2);
    });

    test('CH-7 dua blok sejudul berbagi satu folder: folder ada berarti '
        'keduanya aman; folder hilang berarti keduanya keluar', () async {
      final m = await siapkan([
        buat('Fisika', isi: 'a'),
        buat('Fisika', isi: 'b'),
      ]);
      expect(await Store.sapuCatatanHilang(m, kini: kini), 0);
      expect(m.catatan.length, 2);

      await hapusFolder('Fisika');
      expect(await Store.sapuCatatanHilang(m, kini: kini), 2);
      expect(m.catatan, isEmpty);
      expect((isiArsip(semuaArsip().single)['catatan'] as List).length, 2);
    });

    test('CH-8 (S18) arsip tak bisa ditulis: tidak ada yang dibuang, di memori '
        'maupun di state.json', () async {
      final m = await siapkan([
        buat('Fisika Dasar'),
        buat('Kalkulus'),
        buat('Statistika'),
      ]);
      await hapusFolder('Kalkulus');
      File(jalur('Data/Arsip-lama')).writeAsStringSync('bukan folder');
      final stateSebelum = File(jalur('state.json')).readAsBytesSync();

      expect(await Store.sapuCatatanHilang(m, kini: kini), 0);

      expect(
        m.catatan.map((c) => c.judul),
        ['Fisika Dasar', 'Kalkulus', 'Statistika'],
        reason: 'blok dikeluarkan dari memori sebelum arsipnya tertulis',
      );
      expect(File(jalur('state.json')).readAsBytesSync(), stateSebelum);
    });

    test('CH-8b state.json gagal ditulis sesudah arsip: blok dikembalikan ke '
        'tempat semula, urutannya sama; arsip tidak dihapus', () async {
      final m = await siapkan([
        buat('Fisika Dasar'),
        buat('Kalkulus'),
        buat('Statistika'),
      ]);
      await hapusFolder('Kalkulus');
      Directory(jalur('state.json.tmp')).createSync();
      final stateSebelum = File(jalur('state.json')).readAsBytesSync();

      expect(await Store.sapuCatatanHilang(m, kini: kini), 0);

      expect(
        m.catatan.map((c) => c.judul),
        ['Fisika Dasar', 'Kalkulus', 'Statistika'],
        reason: 'blok tidak dikembalikan ke posisinya',
      );
      expect(File(jalur('state.json')).readAsBytesSync(), stateSebelum);
      expect(semuaArsip().length, 1, reason: 'arsip yang sudah ada dihapus');
    });

    test('CH-9 idempoten: sapuan kedua tidak menemukan apa pun dan tidak '
        'membuat arsip baru', () async {
      final m = await siapkan([buat('Fisika Dasar'), buat('Kalkulus')]);
      await hapusFolder('Kalkulus');

      expect(await Store.sapuCatatanHilang(m, kini: kini), 1);
      expect(semuaArsip().length, 1);
      expect(await Store.sapuCatatanHilang(m, kini: kini), 0);
      expect(semuaArsip().length, 1, reason: 'sapuan kedua membuat arsip');
      expect(m.catatan.map((c) => c.judul), ['Fisika Dasar']);
    });

    test(
      'CH-9b sapuEntriHantu dan sapuBerkasYatim tetap seperti semula: '
      'atribut yang hilang di folder yang ADA saja yang dibuang, blok tidak',
      () async {
        final c = buat('Kalkulus');
        final m = await siapkan([c]);
        final blok = m.catatan.single;
        final folder = await Store.folderCatatan('Kalkulus');
        blok.foto.add(Foto(nama: 'papan', berkas: '$folder/papan.jpg'));

        expect(await Store.sapuEntriHantu(m), 1);
        expect(blok.foto, isEmpty);
        expect(m.catatan.length, 1, reason: 'sapuEntriHantu membuang blok');

        await hapusFolder('Kalkulus');
        expect(
          await Store.sapuEntriHantu(m),
          0,
          reason: 'folder tak ada = tak tahu',
        );
        expect(m.catatan.length, 1);
      },
    );

    test('CH-10 teks kabar', () {
      expect(
        teksCatatanDiarsip(1),
        '1 catatan dipindahkan ke arsip karena foldernya tidak ada.',
      );
      expect(
        teksCatatanDiarsip(12),
        '12 catatan dipindahkan ke arsip karena foldernya tidak ada.',
      );
    });

    // ─── layar ───

    testWidgets('CH-11 halaman Catatan: blok yang foldernya dihapus hilang '
        'dari daftar dan kabarnya tampil; blok utuh tetap', (tester) async {
      layar(tester);
      final lamaNyata = DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch;
      final m = (await tester.runAsync(() async {
        final s = await siapkan([
          buat('Fisika Dasar', ubah: lamaNyata),
          buat('Kalkulus', ubah: lamaNyata),
        ]);
        await hapusFolder('Kalkulus');
        return s;
      }))!;
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            home: CatatanScreen(state: m),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 900));
      });
      await jeda(tester);

      expect(tester.takeException(), isNull);
      expect(m.catatan.map((c) => c.judul), ['Fisika Dasar']);
      expect(find.text('Fisika Dasar'), findsWidgets);
      expect(
        find.text('Kalkulus'),
        findsNothing,
        reason: 'blok yang foldernya hilang masih tampil di daftar',
      );
      expect(
        find.text('1 catatan dipindahkan ke arsip karena foldernya tidak ada.'),
        findsOneWidget,
      );
      final arsip = semuaArsip();
      expect(arsip.length, 1);
      expect(
        ((isiArsip(arsip.single)['catatan'] as List).single as Map)['judul'],
        'Kalkulus',
      );
    });

    testWidgets('CH-12 halaman Catatan di penyimpanan yang tak sehat: tidak '
        'ada blok yang dikeluarkan', (tester) async {
      layar(tester);
      final lamaNyata = DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch;
      final s = Store.bawaan()
        ..catatan.addAll([
          buat('Fisika Dasar', ubah: lamaNyata),
          buat('Kalkulus', ubah: lamaNyata),
        ]);
      await tester.runAsync(() async {
        await Store.save(s);
        Directory(jalur('Data')).createSync(recursive: true);
      });
      expect(Store.penyimpananSehat, isFalse);
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            home: CatatanScreen(state: s),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await jeda(tester);

      expect(
        s.catatan.length,
        2,
        reason: 'blok dikeluarkan di penyimpanan tak sehat',
      );
      expect(find.textContaining('dipindahkan ke arsip'), findsNothing);
      expect(semuaArsip(), isEmpty);
    });

    Future<void> pasangApp(
      WidgetTester tester,
      AppState s, {
      int diarsipkan = 0,
    }) async {
      final terbukaLama = Kunci.terbuka;
      addTearDown(() {
        Kunci.buka();
        Kunci.terbuka = terbukaLama;
      });
      s.settings.pembukaMs = 0;
      const kanal = MethodChannel('workspace/native');
      final pesan =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      pesan.setMockMethodCallHandler(kanal, (c) async => null);
      addTearDown(() => pesan.setMockMethodCallHandler(kanal, null));
      await tester.pumpWidget(App(state: s, catatanDiarsip: diarsipkan));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await jeda(tester);
    }

    testWidgets('CH-13 aplikasi dibuka sesudah blok dikeluarkan: kabarnya '
        'tampil satu kali; tanpa blok yang dikeluarkan tidak ada kabar', (
      tester,
    ) async {
      layar(tester);
      await pasangApp(tester, Store.bawaan(), diarsipkan: 2);
      expect(
        find.text('2 catatan dipindahkan ke arsip karena foldernya tidak ada.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await pasangApp(tester, Store.bawaan());
      expect(find.textContaining('dipindahkan ke arsip'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('CH-14 sumber: main.dart menyapu SESUDAH sapuEntriHantu dan '
        'meneruskan jumlahnya; halaman Catatan menyapu; tautan FAQ ada', () {
      final main = File('lib/main.dart').readAsStringSync();
      final hantu = main.indexOf('Store.sapuEntriHantu(');
      final hilang = main.indexOf('Store.sapuCatatanHilang(');
      expect(hantu, greaterThan(-1));
      expect(
        hilang,
        greaterThan(hantu),
        reason: 'sapuCatatanHilang harus sesudah sapuEntriHantu',
      );
      expect(main, contains('kecualiId: {?tanda?.blokId}'));
      expect(main, contains('catatanDiarsip: catatanDiarsip'));

      final catatan = File('lib/screens/catatan.dart').readAsStringSync();
      expect(catatan, contains('Store.sapuCatatanHilang('));
      expect(catatan, contains('Store.penyimpananSehat'));
      expect(catatan, contains('kecualiId: {?blokRekam, ?tanda?.blokId}'));

      expect(
        File('lib/screens/storage.dart').readAsStringSync(),
        contains("'catatan-folder-hilang'"),
      );
      final faq = kFaq.firstWhere((e) => e.id == 'catatan-folder-hilang');
      expect(faq.kategori, 'Data');
      expect(faq.tanya, 'Kenapa catatan saya hilang setelah folder dihapus?');
      for (final kata in [
        'catatan-hilang.json',
        'sepuluh menit',
        'Data/Arsip-lama',
      ]) {
        expect(faq.jawab, contains(kata));
      }
    });
  });

  // ══ Rilis 7: keuangan (nominal ketat, akun, kategori, catat, migrasi) ═════

  group('Rilis 7: Money.jumlahKetat', () {
    final batas = 'Nominal di atas batas ${Money.penuh(Money.maks)}.';

    test('J-1 jumlah potongan: pemisah +, baris baru, titik koma, koma-spasi; '
        'satuan dan Rp dibaca; potongan kosong dilewati', () {
      expect(Money.jumlahKetat('10K + 23.500').nilai, 33500);
      expect(Money.jumlahKetat('1,3 juta').nilai, 1300000);
      expect(Money.jumlahKetat('25rb').nilai, 25000);
      expect(Money.jumlahKetat('10rb\n20rb').nilai, 30000);
      expect(Money.jumlahKetat('10rb; 5rb').nilai, 15000);
      expect(Money.jumlahKetat('10rb, 20rb').nilai, 30000);
      expect(Money.jumlahKetat('Rp 25.000').nilai, 25000);
      expect(Money.jumlahKetat(' 10K +  + 5K ').nilai, 15000);
      expect(Money.jumlahKetat('10K + 23.500').galat, isNull);
    });

    test('J-2 satu potongan yang tak terbaca menggagalkan SEMUANYA; kalimat '
        'galat persis; nominal kelewat besar DITOLAK, tak pernah dijepit', () {
      // Beda dari parseList, yang membuang "abc" diam-diam dan menjumlah sisanya.
      expect(Money.parseList('10K + abc'), [10000]);
      final r = Money.jumlahKetat('10K + abc');
      expect(r.nilai, isNull, reason: 'potongan tak terbaca dibuang diam-diam');
      expect(r.galat, 'Nominal tidak terbaca: "abc".');

      expect(Money.jumlahKetat('').galat, 'Nominal belum diisi.');
      expect(Money.jumlahKetat('   ').galat, 'Nominal belum diisi.');
      expect(Money.jumlahKetat('+ ;').galat, 'Nominal belum diisi.');
      expect(Money.jumlahKetat('-5rb').galat, 'Nominal tidak boleh negatif.');
      expect(
        Money.jumlahKetat('10rb + -5rb').galat,
        'Nominal tidak boleh negatif.',
      );
      expect(Money.jumlahKetat('0').galat, 'Nominal harus lebih dari nol.');
      expect(Money.jumlahKetat('0 + 0').galat, 'Nominal harus lebih dari nol.');

      // Batas: tepat maks diterima, satu di atasnya ditolak.
      expect(Money.jumlahKetat('${Money.maks}').nilai, Money.maks);
      expect(Money.jumlahKetat('${Money.maks + 1}').galat, batas);
      expect(Money.jumlahKetat('${Money.maks} + 1').galat, batas);
      expect(
        Money.jumlahKetat('${Money.maks} + ${Money.maks}').galat,
        batas,
        reason: 'dua potongan yang masing-masing sebesar batas lolos',
      );
      expect(
        Money.jumlahKetat('${Money.maks - 5} + 5').nilai,
        Money.maks,
        reason: 'jumlah yang pas di batas ditolak',
      );
      // Angka belasan digit tidak melingkar jadi negatif atau terjepit.
      expect(Money.jumlahKetat('99999999999999999999').galat, batas);
      expect(Money.jumlahKetat('999999999999 juta').galat, batas);
      expect(Money.jumlahKetat('9223372036854775807 + 1').galat, batas);
    });

    test('J-3 properti: untuk 600 ketikan acak hasilnya SELALU jumlah di '
        'antara 1 dan batas, atau kalimat galat, tak pernah keduanya', () {
      final r = Random(7);
      const bahan = [
        '1',
        '25',
        '000',
        '99999999999999',
        'rb',
        'k',
        'jt',
        'juta',
        '.',
        ',',
        ' ',
        ' + ',
        '\n',
        ';',
        '-',
        'abc',
        'Rp',
        '3,5',
        '1.000',
      ];
      for (var i = 0; i < 600; i++) {
        final teks = [
          for (var j = 0; j < 1 + r.nextInt(8); j++)
            bahan[r.nextInt(bahan.length)],
        ].join();
        final h = Money.jumlahKetat(teks);
        if (h.nilai != null) {
          expect(h.galat, isNull, reason: '"$teks" punya nilai DAN galat');
          expect(h.nilai, greaterThan(0), reason: '"$teks"');
          expect(h.nilai, lessThanOrEqualTo(Money.maks), reason: '"$teks"');
        } else {
          expect(
            h.galat,
            isNotNull,
            reason: '"$teks" tanpa nilai maupun galat',
          );
          expect(h.galat, isNotEmpty);
        }
      }
    });
  });

  // ══ Rilis 7: C6 grafik pie dan batang, D1 Statistics ════════════════════

  // ══ Rilis 7: B6 pengingat per task dan per block ════════════════════════




  // ══ teks rilis 7.6.1: versi, catatan rilis, About, tutorial, tips, FAQ ═══


  // ══ Tahap 4a: halaman Koleksi, isi koleksi, daftar buatan ═══════════════


  // ══ Tahap 5: Workspace sebagai tampilan Koleksi ═════════════════════════


  // ══ Ronde penyempurnaan (5 Nov 2026) ════════════════════════════════════
  //
  // Lima keputusan Hadi: Workspace dibersihkan (diuji di U1, U2, U3, U5, U6,
  // T5-3, T5-5), kode mati dibuang, latar ikut saat jenis koleksi diubah,
  // pengingat dan putaran dilebur ke koleksi, lalu tips dan teks bantuan.
  // Ditambah satu permintaan di tengah jalan: urutan entri bisa diatur.


  group('Rilis 8.0.0: tinggal Catatan', () {
    String baca(String jalur) => File(jalur).readAsStringSync();

    Future<void> pasangApp(WidgetTester tester, AppState s) async {
      final terbukaLama = Kunci.terbuka;
      addTearDown(() => Kunci.terbuka = terbukaLama);
      Kunci.terbuka = true;
      s.settings.pembukaMs = 0;
      const kanal = MethodChannel('workspace/native');
      final pesan =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      pesan.setMockMethodCallHandler(kanal, (c) async => null);
      addTearDown(() => pesan.setMockMethodCallHandler(kanal, null));
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(App(state: s));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('V8-1 aplikasi langsung membuka Catatan, tanpa tutorial, '
        'tanpa titik halaman; sidebar hanya Settings, Storage, Backup, '
        'About', (tester) async {
      await pasangApp(tester, Store.bawaan());
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(CatatanScreen), findsOneWidget);
      expect(find.byType(PageView), findsNothing);

      await tester.tap(find.byIcon(Icons.menu_rounded));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (final ada in ['Settings', 'Storage', 'Backup', 'About']) {
        // Sidebar bisa digulir; yang di bawah lipatan dicari dulu.
        await tester.scrollUntilVisible(
          find.text(ada),
          80,
          scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first,
        );
        expect(find.text(ada), findsOneWidget, reason: ada);
      }
      for (final hilang in [
        'Workspace',
        'Koleksi',
        'Sholat',
        'Personalitas',
        'Ulangi tutorial',
      ]) {
        expect(find.text(hilang), findsNothing, reason: hilang);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('V8-2 pangkasFiturLama menghapus Data/Todo, Data/Koleksi, snapshot '
        'harian, dan berkas Quote/FYI/Afirmasi; Data/Catatan dan Arsip-lama '
        'tetap; block dan setelan sholat dikosongkan', () async {
      final akar = tmp.path;
      for (final d in [
        'Data/Todo/abc',
        'Data/Koleksi/x1',
        'Data/2026/10',
        'Data/Catatan/Kuliah',
        'Data/Arsip-lama/lama',
      ]) {
        Directory('$akar/$d').createSync(recursive: true);
      }
      File('$akar/Data/Todo/abc/belum.json').writeAsStringSync('[]');
      File('$akar/Data/2026/10/2026-10-01.json').writeAsStringSync('{}');
      File('$akar/Data/Catatan/Kuliah/catatan.txt').writeAsStringSync('isi');
      File('$akar/Data/Arsip-lama/lama/README.txt').writeAsStringSync('r');
      for (final n in ['quote.txt', 'fyi.txt', 'afirmasi.txt']) {
        File('$akar/$n').writeAsStringSync('satu');
      }

      final s = Store.bawaan();
      s.blocks.add(Block(id: 'b1', name: 'Rumah', type: BlockType.todo));
      s.settings.sholatLokasi['kota'] = 'Kota Uji';
      s.settings.sholatAlarm['subuh'] = true;
      s.catatan.add(Catatan(id: 'c1', judul: 'Kuliah', isi: 'isi'));

      expect(await Store.pangkasFiturLama(s), isTrue);
      expect(Directory('$akar/Data/Todo').existsSync(), isFalse);
      expect(Directory('$akar/Data/Koleksi').existsSync(), isFalse);
      expect(Directory('$akar/Data/2026').existsSync(), isFalse);
      for (final n in ['quote.txt', 'fyi.txt', 'afirmasi.txt']) {
        expect(File('$akar/$n').existsSync(), isFalse, reason: n);
      }
      expect(
        File('$akar/Data/Catatan/Kuliah/catatan.txt').readAsStringSync(),
        'isi',
      );
      expect(Directory('$akar/Data/Arsip-lama/lama').existsSync(), isTrue);
      expect(s.blocks, isEmpty);
      expect(s.settings.sholatLokasi, isEmpty);
      expect(s.settings.sholatAlarm, isEmpty);
      expect(s.catatan.single.tajuk, 'Kuliah');

      // Dijalankan lagi (tiap aplikasi dibuka): tak ada yang berubah.
      expect(await Store.pangkasFiturLama(s), isFalse);
    });

    test('V8-3 main.dart memangkas sebelum apa pun, tanpa onboarding, '
        'tanpa pengingat; Backup tak lagi membawa todo, koleksi, snapshot', () {
      final main = baca('lib/main.dart');
      expect(main, contains('Store.pangkasFiturLama(state)'));
      expect(main, isNot(contains('OnboardingScreen')));
      expect(main, isNot(contains('IngatTugas')));
      expect(main, isNot(contains('bagianMasuk')));

      final backup = baca('lib/screens/backup.dart');
      expect(backup, contains("'versi': 3"));
      for (final k in ["j.remove('todo')", "j.remove('koleksi')", "j.remove('snapshot')"]) {
        expect(backup, contains(k));
      }
      expect(backup, isNot(contains('bacaKoleksiMentah')));
    });

    test('V8-4 versi 9.7.0+34 di pubspec dan About; riwayat 9.7.0 paling '
        'atas', () {
      expect(baca('pubspec.yaml'), contains('version: 9.7.0+34'));
      expect(kVersi, '9.7.0');
      expect(kRiwayat.first.$1, '9.7.0');
    });

    test('V8-5 Android: receiver pengingat, sholat, task, dan boot dicabut; '
        'impor ke Koleksi dicabut; Simpan ke Catatan tetap; pembersih '
        'dipanggil di onCreate', () {
      final mf = baca('android/app/src/main/AndroidManifest.xml');
      for (final hilang in [
        'PengingatReceiver',
        'SholatReceiver',
        'PengingatTugasReceiver',
        'BootReceiver',
        'Impor ke Koleksi',
        'permission.SCHEDULE_EXACT_ALARM"',
      ]) {
        expect(mf, isNot(contains(hilang)), reason: hilang);
      }
      expect(mf, contains('Simpan ke Catatan'));
      expect(mf, contains('RekamService'));

      const kt = 'android/app/src/main/kotlin/com/hadi/workspace';
      for (final f in [
        'Pengingat',
        'PengingatTugas',
        'SholatAlarm',
        'KontenStore',
        'BootReceiver',
      ]) {
        expect(File('$kt/$f.kt').existsSync(), isFalse, reason: f);
      }
      expect(baca('$kt/MainActivity.kt'), contains('PangkasFiturLama.jalankan(this)'));
      final p = baca('$kt/PangkasFiturLama.kt');
      for (final pref in ['workspace_pengingat', 'workspace_tugas', 'workspace_sholat']) {
        expect(p, contains(pref));
      }
    });

    testWidgets('V8-7 Settings: hanya Reset Catatan, tanpa bagian Workspace '
        'dan sakelar pengingat', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: SettingsScreen(state: Store.bawaan())),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.scrollUntilVisible(
        find.text('Reset Catatan'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Reset Catatan'), findsOneWidget);
      expect(find.text('Reset Workspace'), findsNothing);
      expect(find.byKey(const ValueKey('sakelar-ingat-tugas')), findsNothing);
      expect(find.byKey(const ValueKey('setelan-workspace')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('V8-6 halaman dan berkas fitur yang dihapus tidak ada lagi di lib', () {
      for (final f in [
        'lib/screens/workspace.dart',
        'lib/screens/koleksi.dart',
        'lib/screens/sholat.dart',
        'lib/screens/personalitas.dart',
        'lib/screens/pengingat.dart',
        'lib/koleksi_data.dart',
        'lib/tampilan_data.dart',
        'lib/pengingat_tugas.dart',
        'lib/tutorial.dart',
        'lib/halaman.dart',
        'lib/content.dart',
      ]) {
        expect(File(f).existsSync(), isFalse, reason: f);
      }
    });
  });
}

// ══ pembantu uji Workspace v2 ═══════════════════════════════════════════

/// Hari PDR acuan uji Workspace v2: Jumat 2 sampai Senin 5 Oktober, dan Kamis
/// 8 Oktober 2026 (dijaga uji "tanggal acuan uji memang jatuh di hari yang
/// dimaksud").
const _jumat = '2026-10-02';
const _senin = '2026-10-05';

/// Milidetik jam lokal.
int _ms(int y, int m, int d, [int jam = 12, int menit = 0]) =>
    DateTime(y, m, d, jam, menit).millisecondsSinceEpoch;

/// State skema 2 pada hari PDR [tanggal] dengan satu To Do Block kosong per
/// id di [blok], urut sesuai daftar. Nama block = `Block <id>`.
AppState _stateTodo(String tanggal, [List<String> blok = const ['rumah']]) {
  final s = Store.bawaan()..tanggal = tanggal;
  for (var i = 0; i < blok.length; i++) {
    s.blocks.add(
      Block(
        id: blok[i],
        type: BlockType.todo,
        name: 'Block ${blok[i]}',
        order: i,
        createdAt: 1700000000000,
      ),
    );
    s.todo[blok[i]] = IsiTodo.kosong(blok[i])..kotor = true;
  }
  return s;
}

/// Seluruh berkas di bawah [d]: jalur relatif ke isinya.
Map<String, String> _isiFolder(Directory d) => {
  for (final e in d.listSync(recursive: true))
    if (e is File)
      e.path.substring(d.path.length).replaceAll(r'\', '/'): e
          .readAsStringSync(),
};

/// State 6.6.1 yang realistis (rancangan Workspace v2 bagian 9.5): To Do
/// Block yang berbagi tugas dan yang tidak, tugas selesai, tugas yang tak
/// dirujuk, block arsip, rujukan lama di `note`, dan block checklist, note,
/// schedule, financial. Hari PDR Senin 5 Oktober 2026.
Map<String, dynamic> _fixtureLama() => {
  'tanggal': '2026-10-05',
  'saldo': 150000,
  'settings': {...Settings().toJson(), 'aksen': 'biru'},
  'blocks': [
    {
      'id': 't1',
      'type': 'todo',
      'name': 'Rumah',
      'order': 0,
      'createdAt': 1757000000000,
      'poolIds': ['a', 'b', 'x', 'hantu', 'a'],
      'centang': {'a': 1759600000000},
      'days': {
        'senin': {'menu': '', 'items': [], 'mulai': 480, 'selesai': 540},
      },
    },
    {
      'id': 't2',
      'type': 'todo',
      'name': 'Kampus',
      'order': 1,
      'createdAt': 1757000000001,
      'poolIds': ['x'],
    },
    {
      'id': 't3',
      'type': 'todo',
      'name': 'Lama',
      'order': 2,
      'createdAt': 1757000000002,
      'archivedAt': 1758000000000,
      'poolIds': ['c'],
    },
    {
      'id': 't4',
      'type': 'todo',
      'name': 'Kuno',
      'order': 3,
      'createdAt': 1757000000003,
      'note': 'd',
      'items': [
        {
          'id': 'i9',
          'text': 'Item kuno',
          'done': false,
          'createdAt': 1750000000000,
        },
      ],
    },
    {
      'id': 'c1',
      'type': 'checklist',
      'name': 'Habit',
      'order': 4,
      'createdAt': 1757000000004,
      'items': [
        {
          'id': 'i1',
          'text': 'Minum air',
          'done': true,
          'createdAt': 1757000000004,
        },
      ],
    },
    {
      'id': 's1',
      'type': 'schedule',
      'name': 'Gym',
      'order': 5,
      'createdAt': 1757000000005,
      'days': {
        'senin': {'menu': 'Push', 'items': [], 'mulai': 480, 'selesai': 540},
      },
      'hasil': 'terjadi',
    },
    {
      'id': 'n1',
      'type': 'note',
      'name': 'Jurnal',
      'order': 6,
      'createdAt': 1757000000006,
      'note': 'Hari yang baik',
    },
    {
      'id': 'f1',
      'type': 'financial',
      'name': 'Financial',
      'order': 7,
      'createdAt': 1757000000007,
      'masuk': [
        {'id': 'm1', 'nominal': 50000, 'catatan': 'honor', 'at': 1759640000000},
      ],
      'keluar': [
        {'id': 'k1', 'nominal': 15000, 'catatan': 'makan', 'at': 1759650000000},
      ],
    },
  ],
  'pool': [
    {
      'id': 'a',
      'text': 'Buka blokiran rekening',
      'tanggal': '2026-10-10',
      'prioritas': 1,
      'selesai': false,
      'createdAt': 1758800000000,
    },
    {
      'id': 'b',
      'text': 'Bayar listrik',
      'prioritas': 0,
      'selesai': true,
      'createdAt': 1758900000000,
      'selesaiAt': _ms(2026, 10, 5, 10),
    },
    {
      'id': 'x',
      'text': 'Kumpul tugas',
      'prioritas': 0,
      'selesai': false,
      'createdAt': 1759000000000,
    },
    {
      'id': 'c',
      'text': 'Arsip lama',
      'prioritas': 0,
      'selesai': false,
      'createdAt': 1759100000000,
    },
    {
      'id': 'd',
      'text': 'Tugas kuno',
      'prioritas': 0,
      'selesai': false,
      'createdAt': 1759200000000,
    },
    {
      'id': 'e',
      'text': 'Servis motor',
      'prioritas': 0,
      'selesai': false,
      'createdAt': 1756000000000,
    },
    {
      'id': 'g',
      'text': 'Bayar kos',
      'prioritas': 0,
      'selesai': true,
      'createdAt': 1755000000000,
      'selesaiAt': 1755500000000,
    },
  ],
  'catatan': [
    {
      'id': 'cat1',
      'judul': 'Kalkulus',
      'isi': 'Limit',
      'createdAt': 1750000000000,
      'ubahAt': 1750000000000,
    },
  ],
  'acara': [],
  'wishlist': [
    {
      'id': 'w1',
      'nama': 'Sepatu',
      'harga': 300000,
      'status': 'incar',
      'createdAt': 1750000000000,
    },
  ],
  'riwayat': [
    {
      'tanggal': '2026-10-04',
      'selesai': 1,
      'total': 2,
      'masuk': 0,
      'keluar': 5000,
      'saldo': 150000,
      'blockAktif': 6,
      'todoSelesai': 1,
      'todoTotal': 3,
      'jadwalTotal': 1,
      'jadwalTerjadi': 1,
    },
  ],
};
