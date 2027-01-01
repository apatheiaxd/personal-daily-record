import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:workspace/ai.dart';
import 'package:workspace/lokasi.dart';
import 'package:workspace/models.dart';
import 'package:workspace/pembaruan.dart';
import 'package:workspace/screens/ai.dart';
import 'package:workspace/screens/backup.dart';
import 'package:workspace/screens/catatan.dart';
import 'package:workspace/screens/lokasi.dart';
import 'package:workspace/screens/pembaruan.dart';
import 'package:workspace/screens/settings.dart';
import 'package:workspace/shell.dart';
import 'package:workspace/store.dart';
import 'package:workspace/theme.dart';

class _Jalur extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final String p;
  _Jalur(this.p);
  @override
  Future<String?> getApplicationDocumentsPath() async => p;
  @override
  Future<String?> getApplicationSupportPath() async => p;
  @override
  Future<String?> getExternalStoragePath() async => p;
  @override
  Future<String?> getTemporaryPath() async => p;
}

/// `flutter_test` memasang HttpClient palsu; server uji di sini sungguhan.
class _Jaringan extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pdr832');
    PathProviderPlatform.instance = _Jalur(tmp.path);
    Store.lupakanFolder();
    HttpOverrides.global = _Jaringan();
    AI.setelan.value = const SetelanAI();
  });
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<String> tulis(String blok, String nama, [String isi = 'x']) async {
    final f = File('${await Store.folderCatatan(blok)}/$nama');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(isi);
    return f.path;
  }

  group('blok bernama sama', () {
    test('blok baru melompati nama yang dipakai dan folder sisa', () async {
      final s = AppState(tanggal: '2026-12-31');
      s.catatan.add(Catatan(judul: 'blok 2'));
      expect(await Store.namaBlokBaru(s), 'Blok 3');
      await tulis('Blok 3', 'sisa.m4a');
      expect(await Store.namaBlokBaru(s), 'Blok 4');
    });

    test('ganti nama ke nama yang dipakai diberi akhiran, berkas ikut', () async {
      final s = AppState(tanggal: '2026-12-31');
      final a = Catatan(judul: 'Rapat');
      final b = Catatan(judul: 'Belanja');
      b.rekaman.add(Rekaman(nama: 'r', berkas: await tulis('Belanja', 'r.m4a')));
      s.catatan.addAll([a, b]);
      b.judul = 'rapat';
      expect(await Store.rapikanNamaBlok(s, b, 'Belanja'), isTrue);
      expect(b.judul, 'rapat (2)');
      expect(File(b.rekaman.single.berkas).existsSync(), isTrue);
      expect(b.rekaman.single.berkas, contains('rapat (2)'));
    });

    test('yang terlanjur kembar dipisah tanpa kehilangan berkas', () async {
      final s = AppState(tanggal: '2026-12-31');
      final satu = await tulis('Blok 1', 'satu.m4a');
      final dua = await tulis('Blok 1', 'dua.m4a');
      Rekaman r(String j, int t) => Rekaman(nama: j, berkas: j, createdAt: t);
      final tua = Catatan(judul: 'Blok 1', isi: 'tua', createdAt: 1);
      final muda = Catatan(judul: 'Blok 1', isi: 'muda', createdAt: 2);
      // Sapuan folder bersama membuat keduanya mencatat dua-duanya.
      tua.rekaman.addAll([r(satu, 10), r(dua, 99)]);
      muda.rekaman.addAll([r(dua, 20), r(satu, 99)]);
      s.catatan.addAll([muda, tua]);

      expect(await Store.pisahkanBlokKembar(s, kecualiId: {tua.id}), 0);
      expect(await Store.pisahkanBlokKembar(s), 1);
      expect(tua.judul, 'Blok 1');
      expect(muda.judul, 'Blok 1 (2)');
      expect(tua.rekaman.map((e) => e.berkas), [satu]);
      expect(muda.rekaman.single.berkas, contains('Blok 1 (2)'));
      expect(File(satu).existsSync(), isTrue);
      expect(File(muda.rekaman.single.berkas).existsSync(), isTrue);
      final f = await Store.folderCatatan('Blok 1 (2)');
      expect(File('$f/catatan.txt').readAsStringSync(), contains('muda'));
      expect(await Store.pisahkanBlokKembar(s), 0);
    });
  });

  group('hapus blok', () {
    test('semua berkasnya terhapus, milik blok lain tidak', () async {
      final s = AppState(tanggal: '2026-12-31');
      final c = Catatan(judul: 'A', isi: 'isi');
      final bersama = await tulis('A', 'bersama.m4a');
      c.rekaman.add(Rekaman(nama: 'r', berkas: await tulis('A', 'r.m4a')));
      c.rekaman.add(Rekaman(nama: 'b', berkas: bersama));
      c.foto.add(Foto(nama: 'f', berkas: await tulis('A', 'f.jpg')));
      final lain = Catatan(judul: 'B')
        ..rekaman.add(Rekaman(nama: 'b', berkas: bersama));
      s.catatan.addAll([c, lain]);
      await Store.tulisCatatanTxt(c);

      expect(await Store.hapusBerkasBlok(s, c), 0);
      final d = Directory(await Store.folderCatatan('A'));
      expect(d.listSync().map((e) => e.path.split(RegExp(r'[\\/]')).last), [
        'bersama.m4a',
      ]);
      lain.rekaman.clear();
      await Store.hapusBerkasBlok(s, c);
      expect(d.existsSync(), isFalse);
    });

    testWidgets('dari dalam editor berkasnya ikut hilang', (t) async {
      late AppState s;
      late Catatan c;
      late String jalur;
      await t.runAsync(() async {
        s = AppState(tanggal: '2026-12-31');
        jalur = await tulis('A', 'r.m4a');
        c = Catatan(judul: 'A')..rekaman.add(Rekaman(nama: 'r', berkas: jalur));
        s.catatan.add(c);
      });
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: EditorCatatan(state: s, catatan: c),
        ),
      );
      await t.tap(find.byTooltip('Hapus'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('1 rekaman'), findsOneWidget);
      await t.tap(find.text('Hapus'));
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      }
      expect(s.catatan, isEmpty);
      expect(File(jalur).existsSync(), isFalse);
    });
  });

  group('sambungkan HP', () {
    test('alamat server wajib https', () {
      expect(rapikanAlamat(' contoh.test/ '), 'https://contoh.test');
      expect(() => rapikanAlamat('http://contoh.test'), throwsA(isA<GalatLokasi>()));
      expect(() => rapikanAlamat(''), throwsA(isA<GalatLokasi>()));
    });
  });

  group('AI', () {
    late HttpServer srv;
    late SetelanAI s;
    var kode = 200;
    String? jenis, izin;
    var badan = '';
    var jawab = '';

    setUp(() async {
      kode = 200;
      srv = await HttpServer.bind('127.0.0.1', 0);
      srv.listen((r) async {
        jenis = r.headers.contentType?.toString();
        izin = r.headers.value('authorization');
        badan = '${r.uri.path}\n${latin1.decode(await r.expand((e) => e).toList())}';
        r.response.statusCode = kode;
        r.response.headers.contentType = ContentType.json;
        r.response.write(jawab);
        await r.response.close();
      });
      s = SetelanAI(
        alamat: 'http://127.0.0.1:${srv.port}/v1/',
        kunci: 'kunci-uji',
        modelTeks: 'teks',
        modelSuara: 'suara',
      ).rapi();
    });
    tearDown(() => srv.close(force: true));

    test('teks dan suara memakai bentuk API OpenAI', () async {
      jawab = '{"choices":[{"message":{"content":" rapi "}}]}';
      expect(await PermintaanAI(s).teks('perintah', 'isi'), 'rapi');
      expect(izin, 'Bearer kunci-uji');
      expect(badan, startsWith('/v1/chat/completions'));

      final f = File('${tmp.path}/2026-01-01 10.00.00.m4a')
        ..writeAsStringSync('SUARA');
      jawab = '{"text":"halo"}';
      expect(await PermintaanAI(s).suara(f), 'halo');
      expect(badan, startsWith('/v1/audio/transcriptions'));
      expect(jenis, startsWith('multipart/form-data; boundary='));
      expect(badan, contains('name="model"\r\n\r\nsuara'));
      expect(badan, contains('\r\n\r\nSUARA\r\n--'));
    });

    test('galat dijelaskan tanpa membocorkan kunci', () async {
      Future<String> coba(int k, String j) async {
        kode = k;
        jawab = j;
        try {
          return await PermintaanAI(s).teks('p', 'i');
        } on GalatAI catch (e) {
          return e.pesan;
        }
      }

      final g = await coba(401, '{"error":{"message":"bad key kunci-uji"}}');
      expect(g, contains('ditolak'));
      expect(g, isNot(contains('kunci-uji')));
      expect(await coba(400, '{"error":{"message":"model x"}}'), contains('model x'));
      expect(await coba(413, ''), contains('terlalu besar'));
      expect(await coba(200, '<html>'), contains('tidak dikenali'));
      expect(await coba(200, '{"choices":[]}'), contains('kosong'));
    });

    test('setelan diperiksa sebelum disimpan', () {
      SetelanAI b(String a, {String k = 'k', String m = 'm'}) =>
          SetelanAI(alamat: a, kunci: k, modelTeks: m).rapi();
      expect(b('api.contoh.test/v1/chat/completions').alamat, 'https://api.contoh.test/v1');
      expect(b('http://192.168.1.5:11434/v1').alamat, 'http://192.168.1.5:11434/v1');
      expect(() => b('http://api.contoh.test'), throwsA(isA<GalatAI>()));
      expect(() => b('http://10.contoh.test'), throwsA(isA<GalatAI>()));
      expect(() => b('a.test', k: 'dua kata'), throwsA(isA<GalatAI>()));
      expect(() => b('a.test', m: ''), throwsA(isA<GalatAI>()));
    });

    test('kunci tidak ada di state maupun cadangan', () async {
      AI.setelan.value = s;
      final paket = jsonEncode(await rakitCadangan(AppState(tanggal: '2026-12-31')));
      expect(paket, isNot(contains('kunci-uji')));
    });
  });

  test('cadangan sebelum pembaruan tidak memuat sidik PIN', () async {
    final s = AppState(tanggal: '2026-12-31')..catatan.add(Catatan(judul: 'A', isi: 'isi'));
    s.settings
      ..pinSidik = 'sidik-uji'
      ..pinGaram = 'garam-uji';
    final p = await rakitCadangan(s, tanpaKunci: true);
    final teks = jsonEncode(p);
    expect(teks, isNot(contains('sidik-uji')));
    expect(teks, isNot(contains('garam-uji')));
    expect(teks, contains('"isi"'));
    expect(s.settings.pinSidik, 'sidik-uji');
  });

  group('layar', () {
    const ch = MethodChannel('workspace/native');
    final panggilan = <String>[];
    Map<String, Object?> lokasi = {};
    Object? Function(MethodCall)? khusus;

    setUp(() {
      panggilan.clear();
      khusus = null;
      lokasi = {
        'tersambung': true, 'jalan': true, 'jeda': false, 'selang': 2,
        'antre': 3, 'izin': true, 'izinSelalu': true, 'lokasiHidup': true,
        'baterai': true, 'kode': 200, 'namaHp': 'HP Uji',
      };
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (c) async {
            panggilan.add('${c.method} ${c.arguments ?? ''}'.trim());
            final k = khusus?.call(c);
            if (k != null) return k;
            if (c.method == 'lokasiSetel') {
              final a = c.arguments as Map;
              if (a['jeda'] != null) lokasi['jeda'] = a['jeda'];
              if (a['selang'] != null) lokasi['selang'] = a['selang'];
            }
            return c.method.startsWith('lokasi') ? lokasi : null;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, null),
    );

    Future<void> pasang(WidgetTester t, Widget w, {double huruf = 1}) async {
      t.view.physicalSize = const Size(720, 5200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 2600),
              textScaler: TextScaler.linear(huruf),
            ),
            child: w,
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
    }

    testWidgets('jeda dan selang diteruskan ke perekam', (t) async {
      await pasang(t, const LokasiScreen(alamatBawaan: 'https://contoh.test'));
      expect(find.text('Merekam tiap 2 menit.'), findsOneWidget);
      await t.tap(find.text('5 menit'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Merekam tiap 5 menit.'), findsOneWidget);
      await t.tap(find.text('Jeda'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Dijeda.'), findsOneWidget);
      expect(panggilan, contains('lokasiSetel {selang: 5}'));
      expect(panggilan, contains('lokasiSetel {jeda: true}'));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('semua layar muat di huruf terbesar', (t) async {
      for (final w in <Widget>[
        const LokasiScreen(alamatBawaan: ''),
        const AIScreen(),
        PembaruanScreen(state: AppState(tanggal: '2026-12-31')),
      ]) {
        for (final ada in [true, false]) {
          lokasi['tersambung'] = ada;
          await pasang(t, w, huruf: 2);
          expect(t.takeException(), isNull, reason: '$w');
          await t.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('alamat server hanya ditanyakan kalau tidak ditanam', (t) async {
      lokasi['tersambung'] = false;
      await pasang(t, const LokasiScreen(alamatBawaan: ''));
      expect(find.text('Alamat server'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await pasang(t, const LokasiScreen(alamatBawaan: 'https://contoh.test'));
      expect(find.text('Alamat server'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    Map<String, Object?> rilis(int kode) => {
      'kode': 200,
      'terpasang': 2027,
      'badan': jsonEncode({
        'versi': '8.3.3', 'versi_kode': kode, 'unduh': '/api/hp/unduh/8.3.3',
        'sha256': 'a' * 64, 'ukuran': 100, 'catatan': 'uji',
      }),
    };

    testWidgets('memperbarui: unduh, cadangkan, baru pasang', (t) async {
      khusus = (c) => switch (c.method) {
        'pembaruanCek' => rilis(2028),
        'pembaruanUnduh' => '/x.apk',
        'pembaruanCadangkan' || 'pembaruanPasang' => true,
        _ => null,
      };
      await pasang(t, PembaruanScreen(state: AppState(tanggal: '2026-12-31')));
      await t.tap(find.text('Perbarui'));
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 100));
      }
      final urut = panggilan
          .map((e) => e.split(' ').first)
          .where((e) => e.startsWith('pembaruan') && e != 'pembaruanMaju');
      expect(urut, ['pembaruanCek', 'pembaruanUnduh', 'pembaruanCadangkan', 'pembaruanPasang']);
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('cadangan gagal: tidak dipasang', (t) async {
      khusus = (c) => switch (c.method) {
        'pembaruanCek' => rilis(2028),
        'pembaruanUnduh' => '/x.apk',
        'pembaruanCadangkan' => throw PlatformException(code: 'cadangan'),
        _ => null,
      };
      await pasang(t, PembaruanScreen(state: AppState(tanggal: '2026-12-31')));
      await t.tap(find.text('Perbarui'));
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('tidak dilanjutkan'), findsOneWidget);
      expect(panggilan.any((e) => e.startsWith('pembaruanPasang')), isFalse);
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('kabar versi baru: saat dibuka dan saat kembali, tanpa rekam lokasi', (t) async {
      var kini = DateTime(2027, 1, 1, 8);
      Pembaruan.jam = () => kini;
      addTearDown(() => Pembaruan.jam = DateTime.now);
      lokasi['tersambung'] = false;
      var mati = false;
      khusus = (c) {
        if (c.method != 'pembaruanCek') return null;
        return mati ? throw PlatformException(code: 'jaringan') : rilis(2028);
      };
      int cek() => panggilan.where((e) => e.startsWith('pembaruanCek')).length;
      Future<void> kembali(int menit) async {
        kini = kini.add(Duration(minutes: menit));
        for (final k in [
          AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
          AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed,
        ]) {
          t.binding.handleAppLifecycleStateChanged(k);
        }
        await t.pump();
        await t.pump(const Duration(seconds: 1));
      }

      Future<void> tutupKabar() async {
        await t.pump(const Duration(seconds: 10));
        await t.pump(const Duration(seconds: 2));
        expect(find.text('Versi 8.3.3 tersedia.'), findsNothing);
      }

      await pasang(t, AppShell(state: AppState(tanggal: '2027-01-01'), onTema: () {}));
      await t.pump(const Duration(seconds: 1));
      expect(cek(), 1);
      expect(find.text('Versi 8.3.3 tersedia.'), findsOneWidget);
      await tutupKabar();

      await kembali(5);
      expect(cek(), 1, reason: 'baru saja diperiksa');
      await kembali(15);
      expect(cek(), 2);
      expect(find.text('Versi 8.3.3 tersedia.'), findsNothing, reason: 'baru saja ditawarkan');
      await kembali(61);
      expect(cek(), 3);
      expect(find.text('Versi 8.3.3 tersedia.'), findsOneWidget);
      await tutupKabar();

      // Gagal karena jaringan: dicoba lagi pada kesempatan berikutnya.
      mati = true;
      await kembali(61);
      mati = false;
      await kembali(1);
      expect(cek(), 5);
      expect(find.text('Versi 8.3.3 tersedia.'), findsOneWidget);
      await t.tap(find.text('Lihat'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(PembaruanScreen), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('belum masuk: tombolnya tetap ada, caranya dijelaskan', (t) async {
      lokasi['tersambung'] = false;
      khusus = (c) => c.method == 'pembaruanCek' ? {'kode': 401, 'badan': '', 'terpasang': 2027} : null;
      await pasang(t, SettingsScreen(state: AppState(tanggal: '2027-01-01'), onTema: () {}));
      expect(find.text('Periksa pembaruan'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await pasang(t, PembaruanScreen(state: AppState(tanggal: '2027-01-01')));
      expect(find.textContaining('belum masuk ke servermu'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });

    test('hanya nomor yang lebih besar ditawarkan', () async {
      khusus = (c) => rilis(2027);
      expect(await Pembaruan.cek(), isNull);
      khusus = (c) => rilis(2028);
      expect((await Pembaruan.cek())!.versi, '8.3.3');
      expect(Rilis.dari('{"versi":null,"versi_kode":null}'), isNull);
    });
  });
}
