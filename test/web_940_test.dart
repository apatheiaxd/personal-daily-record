import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:workspace/lokasi.dart';
import 'package:workspace/models.dart';
import 'package:workspace/screens/catatan.dart';
import 'package:workspace/screens/web/chat.dart';
import 'package:workspace/screens/web/evaluasi.dart';
import 'package:workspace/screens/web/hari.dart';
import 'package:workspace/screens/web/jurnal.dart';
import 'package:workspace/screens/web/kalender.dart';
import 'package:workspace/screens/web/linimasa.dart';
import 'package:workspace/screens/web/rekaman.dart';
import 'package:workspace/screens/web/setelan.dart';
import 'package:workspace/screens/web/umum.dart';
import 'package:workspace/server.dart';
import 'package:workspace/shell.dart';
import 'package:workspace/sinkron.dart';
import 'package:workspace/store.dart';
import 'package:workspace/theme.dart';
import 'package:workspace/ubin.dart';
import 'package:workspace/urai.dart';

/// Halaman web dan sinkron, diuji terhadap SERVER ASLINYA.
///
/// Servernya tidak ikut di repo ini. Isi dua variabel lingkungan ini untuk
/// menjalankannya; tanpa itu bagian yang butuh server dilewati:
///   PDR_SERVER = folder daily-record
///   PDR_NODE   = program Node yang punya node:sqlite dengan fts5
final _folderServer = Platform.environment['PDR_SERVER'];
final _node = Platform.environment['PDR_NODE'] ?? 'node';
final _lewati = _folderServer == null ? 'PDR_SERVER tidak diisi' : null;

class _Jalur extends Fake with MockPlatformInterfaceMixin implements PathProviderPlatform {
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

class _Jaringan extends HttpOverrides {}

/// Perantara di depan server: bisa memutus jaringan, atau membuang jawaban
/// sesudah servernya selesai mengerjakan.
class _Perantara {
  final int tujuan;
  late HttpServer srv;
  bool mati = false;
  int telanJawaban = 0;
  String? hanya;
  final jejak = <String>[];
  _Perantara(this.tujuan);

  Future<void> mulai() async {
    srv = await HttpServer.bind('127.0.0.1', 0);
    srv.listen((r) async {
      final isi = await r.fold<List<int>>([], (a, b) => a..addAll(b));
      if (mati) {
        (await r.response.detachSocket(writeHeaders: false)).destroy();
        return;
      }
      jejak.add('${r.method} ${r.uri}');
      final h = HttpClient();
      try {
        final q = await h.openUrl(r.method, Uri.parse('http://127.0.0.1:$tujuan${r.uri}'));
        q.followRedirects = false;
        r.headers.forEach((k, v) {
          if (k != 'host' && k != 'content-length' && k != 'connection' && k != 'transfer-encoding') {
            q.headers.set(k, v);
          }
        });
        q.contentLength = isi.length;
        q.add(isi);
        final j = await q.close();
        final badan = await j.fold<List<int>>([], (a, b) => a..addAll(b));
        final cocok = hanya == null || '${r.method} ${r.uri.path}'.startsWith(hanya!);
        if (telanJawaban > 0 && cocok) {
          telanJawaban--;
          (await r.response.detachSocket(writeHeaders: false)).destroy();
          return;
        }
        r.response.statusCode = j.statusCode;
        j.headers.forEach((k, v) {
          if (k != 'connection' && k != 'transfer-encoding' && k != 'content-length') {
            for (final x in v) {
              r.response.headers.add(k, x);
            }
          }
        });
        r.response.contentLength = badan.length;
        if (r.method != 'HEAD') r.response.add(badan);
        await r.response.close();
      } catch (_) {
        try {
          await r.response.close();
        } catch (_) {}
      } finally {
        h.close(force: true);
      }
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('workspace/native');
  late Directory tmp;
  var berbayar = false;
  final rahasia = <String, String>{};

  setUp(() {
    // Tidak ada uji yang boleh meminta gambar peta ke server sungguhan.
    Ubin.alamatUji = 'http://127.0.0.1:1/{z}/{x}/{y}.png';
    tmp = Directory.systemTemp.createTempSync('pdr940');
    PathProviderPlatform.instance = _Jalur(tmp.path);
    Store.lupakanFolder();
    HttpOverrides.global = _Jaringan();
    berbayar = false;
    rahasia.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      ch,
      (c) async {
        final a = c.arguments;
        switch (c.method) {
          case 'jaringanBerbayar':
            return berbayar;
          case 'rahasiaSimpan':
            rahasia[(a as Map)['nama'] as String] = a['isi'] as String;
            return null;
          case 'rahasiaBaca':
            final x = rahasia[(a as Map)['nama']];
            return x == null || x.isEmpty ? null : x;
          case 'fotoMini':
            return Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 0, 0]);
        }
        return null;
      },
    );
  });
  tearDown(() async {
    Sinkron.lepas();
    await Server.pasang('', null);
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  // ── tanpa server ────────────────────────────────────────────────────────

  group('urai transkrip', () {
    // Jawabannya dibuat oleh urai.js milik web, bukan ditulis tangan.
    test('hasilnya sama dengan web untuk semua bentuk berkas', () {
      final j = jsonDecode(File('test/data/urai-web.json').readAsStringSync()) as Map;
      for (final k in (j['kasus'] as List).cast<Map<Object?, Object?>>()) {
        final r = urai('${k['isi']}', nama: '${k['nama']}', mulai: '08:00');
        final sebab = '${k['nama']}: ${k['isi']}';
        expect(r.cara, k['cara'], reason: sebab);
        expect(r.akhir, k['akhir'], reason: sebab);
        expect([for (final x in r.baris) [x.detik, x.siapa, x.teks]], k['baris'], reason: sebab);
      }
      for (final n in (j['nama'] as List).cast<List<Object?>>()) {
        final r = dariNama('${n[0]}');
        expect([r.tgl, r.mulai], n.sublist(1), reason: '${n[0]}');
      }
    });
    test('teks tanpa waktu tetap masuk', () {
      final r = urai('halo semua\napa kabar', nama: 'a.txt', mulai: '08:00');
      expect(r.cara, 'tanpa');
      expect(r.baris, isNotEmpty);
    });
    test('srt memakai waktu rekaman', () {
      const s = '1\n00:00:05,000 --> 00:00:07,000\nsatu\n\n2\n00:01:00,000 --> 00:01:02,000\ndua\n';
      final r = urai(s, nama: 'a.srt', mulai: '08:00');
      expect(r.cara, 'rekaman');
      expect(r.baris.map((x) => x.detik), [8 * 3600 + 5, 8 * 3600 + 60]);
    });
    test('tanggal dan jam dari nama berkas', () {
      final n = dariNama('2026-12-30 07.15.00.txt');
      expect(n.tgl, '2026-12-30');
      expect(n.mulai, '07:15');
    });
  });

  group('kalender', () {
    test('yang bertabrakan dibagi, yang tidak memakai lebar penuh', () {
      final x = berdampingan([(a: 0, z: 60), (a: 30, z: 90), (a: 60, z: 80), (a: 200, z: 210)]);
      expect(x.map((e) => (e.lajur, e.dari)), [(0, 2), (1, 2), (0, 2), (0, 1)]);
    });
    test('rekaman lewat tengah malam dipotong per hari', () {
      final x = perHari(23 * 3600, 25 * 3600);
      expect(x.map((e) => (e.hari, e.a, e.z)), [(0, 1380.0, 1440.0), (1, 0.0, 60.0)]);
    });
  });

  // ── dengan server asli ──────────────────────────────────────────────────

  group('server asli', skip: _lewati, () {
    late Process proses;
    late Directory data;
    late _Perantara p;
    late AppState s;

    Future<void> nyalakan() async {
      data = Directory.systemTemp.createTempSync('pdrsrv');
      File('${data.path}/pemilik.json').writeAsStringSync('{"nomor":"080000000000"}');
      final sock = await ServerSocket.bind('127.0.0.1', 0);
      final port = sock.port;
      await sock.close();
      proses = await Process.start(
        _node,
        ['src/main.js'],
        workingDirectory: _folderServer,
        environment: {
          'DATA_DIR': data.path,
          'PORT': '$port',
          'KUE_BIASA': '1',
          'ELECTRON_RUN_AS_NODE': '1',
          'KELOLA_SOCK': r'\\.\pipe\pdr-uji-' '$port',
        },
      );
      final siap = Completer<void>();
      proses.stdout.transform(utf8.decoder).listen((t) {
        if (t.contains('"mulai"') && !siap.isCompleted) siap.complete();
      });
      proses.stderr.transform(utf8.decoder).listen((_) {});
      await siap.future.timeout(const Duration(seconds: 20));
      p = _Perantara(port);
      await p.mulai();
    }

    Future<void> masuk() async {
      final alamat = 'http://127.0.0.1:${p.srv.port}';
      await Server.mintaKode(alamat, '0800-0000-0000');
      final f = Directory('${data.path}/keluar').listSync().whereType<File>().firstWhere(
        (f) => f.path.endsWith('.json'),
      );
      final kode = (jsonDecode(f.readAsStringSync()) as Map)['kode'] as String;
      await Server.periksaKode(alamat, '080000000000', kode);
    }

    Future<void> mulai() async {
      await nyalakan();
      await masuk();
      await Store.save(AppState(tanggal: hariIniLokal()));
      s = await Store.load();
      s.catatan.clear();
    }

    Future<void> selesai() async {
      await p.srv.close(force: true);
      proses.kill();
      await proses.exitCode;
      try {
        data.deleteSync(recursive: true);
      } catch (_) {}
    }

    Future<List<Peta>> web() async => (await Server.kirim('GET', 'blok')).daftar('blok');
    Future<void> tulisWeb(int id, Peta isi) => Server.kirim('POST', 'blok/$id', isi);

    Future<Rekaman> rekaman(Catatan c, String nama, int byte) async {
      final f = File('${await Store.folderCatatan(c.tajuk)}/$nama.m4a');
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(List.generate(byte, (i) => i % 251));
      final r = Rekaman(nama: nama, berkas: f.path, durasiMs: 65000);
      c.rekaman.add(r);
      return r;
    }

    group('sinkron', () {
      setUp(mulai);
      tearDown(selesai);

      test('masuk: sesi disimpan, pulih saat dibuka lagi, dan bisa keluar', () async {
        expect(Server.masuk, isTrue);
        expect(rahasia['sesi'], contains('127.0.0.1'));
        await Server.pasang('', null);
        await Server.muat();
        expect(Server.masuk, isTrue);
        expect(await web(), isEmpty);
        await Server.keluar();
        expect(Server.masuk, isFalse);
        expect(rahasia['sesi'], isEmpty);
      });

      test('blok dan berkas HP sampai ke web, lalu tidak dikirim dua kali', () async {
        final c = Catatan(judul: 'Kalkulus', isi: 'satu\ndua', semat: true);
        s.catatan.add(c);
        final r = await rekaman(c, '2026-12-31 08.00.00', 1300000);
        final foto = File('${await Store.folderCatatan(c.tajuk)}/papan.jpg')
          ..writeAsBytesSync([0xff, 0xd8, 0xff, 1, 2]);
        c.foto.add(Foto(nama: 'papan', berkas: foto.path));
        await Sinkron.jalankan(s);
        expect(Sinkron.keadaan.value.galat, isNull);
        final w = await web();
        expect(w.single['judul'], 'Kalkulus');
        expect(w.single['isi'], 'satu\ndua');
        expect(w.single.ya('semat'), isTrue);
        final rek = w.single.daftar('rekaman').single;
        expect((rek['ukuran'], rek['durasi']), (1300000, 65000));
        expect(w.single.daftar('foto').single['nama'], startsWith('papan'));
        // Isinya sama persis.
        final balik = File('${tmp.path}/balik');
        await Server.unduh(rek.angka('id')!, balik);
        expect(balik.readAsBytesSync(), File(r.berkas).readAsBytesSync());
        p.jejak.clear();
        await Sinkron.jalankan(s);
        expect(p.jejak.where((x) => !x.startsWith('GET')), isEmpty);
        expect(await web(), hasLength(1));
      });

      test('blok web turun ke HP, perubahan jalan dua arah per kolom', () async {
        final id = (await Server.kirim('POST', 'blok', const {}, Server.kunciBaru())).angka('id')!;
        await tulisWeb(id, {'judul': 'Dari web', 'isi': 'a'});
        await Sinkron.jalankan(s);
        final c = s.catatan.single;
        expect((c.judul, c.isi), ('Dari web', 'a'));
        // Judul diubah di web, isi diubah di HP: dua-duanya dipakai.
        await tulisWeb(id, {'judul': 'Judul baru', 'isi': 'a'});
        c.isi = 'a b';
        await Sinkron.jalankan(s);
        expect((c.judul, c.isi), ('Judul baru', 'a b'));
        final w = (await web()).single;
        expect((w['judul'], w['isi']), ('Judul baru', 'a b'));
        expect(s.catatan, hasLength(1));
      });

      test('ditulis di dua tempat: tulisan HP jadi blok baru', () async {
        final c = Catatan(judul: 'Rapat', isi: 'awal');
        s.catatan.add(c);
        await Sinkron.jalankan(s);
        await tulisWeb((await web()).single.angka('id')!, {'judul': 'Rapat', 'isi': 'versi web'});
        c.isi = 'versi HP';
        await Sinkron.jalankan(s);
        await Sinkron.jalankan(s);
        final w = await web();
        expect({for (final b in w) b['judul']: b['isi']}, {
          'Rapat': 'versi web',
          'Rapat (HP)': 'versi HP',
        });
        expect({for (final b in s.catatan) b.judul: b.isi}, {
          'Rapat': 'versi web',
          'Rapat (HP)': 'versi HP',
        });
      });

      test('hapus di HP sampai ke web; hapus di web hanya ditandai', () async {
        final a = Catatan(judul: 'A', isi: 'a'), b = Catatan(judul: 'B', isi: 'b');
        s.catatan.addAll([a, b]);
        await rekaman(b, 'suara', 10);
        await Sinkron.jalankan(s);
        await Sinkron.tandaiHapusBlok(a.id);
        s.catatan.remove(a);
        await Sinkron.jalankan(s);
        expect((await web()).map((x) => x['judul']), ['B']);

        await Server.kirim('DELETE', 'blok/${(await web()).single['id']}');
        await Sinkron.jalankan(s);
        expect(s.catatan.single.isi, 'b');
        expect(File(b.rekaman.single.berkas).existsSync(), isTrue);
        expect(Sinkron.tautan(b.id)!.hilang, isTrue);
        expect(await web(), isEmpty);

        await Sinkron.kirimLagi(b.id);
        await Sinkron.jalankan(s);
        expect((await web()).single.daftar('rekaman'), hasLength(1));
        expect(Sinkron.tautan(b.id)!.hilang, isFalse);
      });

      test('berkas: hapus di HP, hapus di web, dan unduh dari web', () async {
        final c = Catatan(judul: 'F', isi: 'x');
        s.catatan.add(c);
        final r1 = await rekaman(c, 'satu', 10);
        final r2 = await rekaman(c, 'dua', 10);
        await Sinkron.jalankan(s);
        await Sinkron.tandaiHapusBerkas(c.id, r1.id);
        c.rekaman.remove(r1);
        await Sinkron.jalankan(s);
        final id = (await web()).single.daftar('rekaman').single.angka('id')!;
        await Server.kirim('DELETE', 'berkas/$id');
        await Sinkron.jalankan(s);
        expect(File(r2.berkas).existsSync(), isTrue);
        expect((await web()).single.daftar('rekaman'), isEmpty, reason: 'tidak dikirim ulang');

        final blok = (await web()).single['id'];
        final d = (await Server.kirim('POST', 'blok/$blok/berkas', {
          'jenis': 'dokumen', 'nama': 'silabus.pdf', 'tipe': 'application/pdf', 'ukuran': 4,
        }, Server.kunciBaru())).angka('id')!;
        await Server.kirimMentah('berkas/$d/potong?mulai=0', utf8.encode('%PDF'));
        await Sinkron.jalankan(s);
        final b = Sinkron.tautan(c.id)!.web.single;
        expect(c.lampiran, isEmpty);
        await Sinkron.ambil(s, c, b);
        expect(File(c.lampiran.single.berkas).readAsStringSync(), '%PDF');
        expect(c.lampiran.single.nama, 'silabus.pdf');
        expect(Sinkron.tautan(c.id)!.web, isEmpty);
        await Sinkron.jalankan(s);
        expect((await web()).single.daftar('dokumen'), hasLength(1));
      });

      test('berkas menunggu Wi-Fi, blok teksnya tetap terkirim', () async {
        berbayar = true;
        final c = Catatan(judul: 'W', isi: 'x');
        s.catatan.add(c);
        await rekaman(c, 'satu', 10);
        await Sinkron.jalankan(s);
        expect((await web()).single.daftar('rekaman'), isEmpty);
        expect(Sinkron.keadaan.value.tungguWifi, 1);
        berbayar = false;
        await Sinkron.jalankan(s);
        expect((await web()).single.daftar('rekaman'), hasLength(1));
      });

      for (final di in ['POST /api/blok', 'POST /api/blok/', 'POST /api/berkas/']) {
        test('jawaban hilang di jalan ($di) tidak menggandakan apa pun', () async {
          final c = Catatan(judul: 'Putus', isi: 'isi');
          s.catatan.add(c);
          await rekaman(c, 'suara', 700000);
          p
            ..hanya = di
            ..telanJawaban = 1;
          await Sinkron.jalankan(s);
          expect(Sinkron.keadaan.value.galat, isNotNull);
          await Sinkron.jalankan(s);
          await Sinkron.jalankan(s);
          expect(Sinkron.keadaan.value.galat, isNull);
          final w = (await web()).single;
          expect((w['judul'], w['isi']), ('Putus', 'isi'));
          expect(w.daftar('rekaman').single['ukuran'], 700000);
          expect((s.catatan.single.judul, s.catatan.single.isi), ('Putus', 'isi'));
        });
      }

      test('blok yang sama sesudah pasang ulang disambung, bukan digandakan', () async {
        s.catatan.add(Catatan(judul: 'Sama', isi: 'isi'));
        await Sinkron.jalankan(s);
        Sinkron.lepas();
        Directory('${tmp.path}/server').deleteSync(recursive: true);
        await Sinkron.jalankan(s);
        expect(s.catatan, hasLength(1));
        expect(await web(), hasLength(1));
      });

      test('blok yang sedang dibuka di editor tidak disentuh', () async {
        final c = Catatan(judul: 'E', isi: 'awal');
        s.catatan.add(c);
        await Sinkron.jalankan(s);
        await tulisWeb((await web()).single.angka('id')!, {'judul': 'E', 'isi': 'web'});
        Sinkron.dibuka.add(c.id);
        await Sinkron.jalankan(s);
        expect(c.isi, 'awal');
        Sinkron.dibuka.remove(c.id);
        await Sinkron.jalankan(s);
        expect(c.isi, 'web');
      });

      test('tanpa jaringan: tulisan antre, dikirim sekali, salinan tampil', () async {
        await Server.ambil('tugas');
        p.mati = true;
        expect(await Server.tulis('POST', 'tugas', {'judul': 'beli pakan'}), isNull);
        expect(Server.jumlahAntre, 1);
        expect((await Server.ambil('tugas')).salinan, isNotNull);
        // Bertahan walau aplikasinya ditutup.
        await Server.muat();
        expect(Server.jumlahAntre, 1);
        p
          ..mati = false
          ..hanya = 'POST /api/tugas'
          ..telanJawaban = 1;
        await Server.kirimAntre().then((_) {}, onError: (_) {});
        await Server.kirimAntre();
        expect(Server.jumlahAntre, 0);
        expect((await Server.ambil('tugas')).data.daftar('belum'), hasLength(1));
      });

      test('blok hilang tanpa dihapus (Reset, cadangan lama): web tetap utuh', () async {
        final c = Catatan(judul: 'Penting', isi: 'jangan hilang');
        s.catatan.add(c);
        await rekaman(c, 'suara', 10);
        await Sinkron.jalankan(s);
        s.catatan.clear();
        await Sinkron.jalankan(s);
        await Sinkron.jalankan(s);
        final w = (await web()).single;
        expect(w['isi'], 'jangan hilang');
        expect(w.daftar('rekaman'), hasLength(1));
        expect(s.catatan.single.isi, 'jangan hilang');
      });

      test('lokasi memakai masuk yang sama', () async {
        final k = await sambungkanLokasi('HP Uji');
        expect(k, isNotNull);
        expect(p.jejak.where((x) => x == 'POST /api/perangkat'), hasLength(1));
        expect(Server.masuk, isTrue, reason: 'masuknya tidak ditutup lagi');
        final d = (await Server.kirim('GET', 'setelan')).peta('lokasi')!;
        expect('$d', contains('HP Uji'));
      });

      test('sesi dicabut: antrean tetap ada dan terkirim sesudah masuk lagi', () async {
        final db = await Server.kirim('GET', 'setelan');
        await Server.kirim('DELETE', 'sesi/${db.daftar('sesi').single['id']}');
        await expectLater(Server.kirim('GET', 'tugas'), throwsA(isA<GalatServer>()));
        expect(Server.masuk, isFalse);
        expect(Server.keadaan.value.habis, isTrue);
      });
    });

    // ── layar ─────────────────────────────────────────────────────────────

    group('layar', () {
      Future<void> tunggu(WidgetTester t, [int kali = 8]) async {
        for (var i = 0; i < kali; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> pasang(WidgetTester t, Widget w, {double huruf = 1}) async {
        t.view.physicalSize = const Size(720, 1520);
        t.view.devicePixelRatio = 2;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            builder: (c, x) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(huruf)),
              child: x!,
            ),
            home: w,
          ),
        );
        await tunggu(t);
      }

      Future<void> isi() async {
        final h = hariIniLokal(), besok = geserTgl(h, 1);
        k(String j, Object b) => Server.kirim('POST', j, b, Server.kunciBaru());
        await k('tugas', {'judul': 'Beli pakan', 'tgl': h, 'jam': '09:00', 'menit': '30'});
        await k('tugas', {'judul': 'Lapor kandang', 'batas': geserTgl(h, -2)});
        await k('tugas', {'judul': 'Tugas besok', 'tgl': besok});
        await k('acara', {'judul': 'Rapat', 'tgl': h, 'jam': '10:00', 'sampai': '11:00', 'tempat': 'Kampus', 'ulang': ''});
        await k('acara', {'judul': 'Bentrok', 'tgl': h, 'jam': '10:30', 'sampai': '', 'tempat': '', 'ulang': ''});
        await k('acara', {'judul': 'Kuliah', 'tgl': h, 'jam': '13:00', 'sampai': '', 'tempat': '', 'ulang': '${urutHari(h)}'});
        await k('acara', {'judul': 'Libur', 'tgl': h, 'jam': '', 'sampai': '', 'tempat': '', 'ulang': ''});
        await k('kebiasaan', {'nama': 'Olahraga', 'ukuran': '20 menit', 'hari': '0123456', 'kali': null});
        await k('kebiasaan', {'nama': 'Lain hari', 'ukuran': '', 'hari': '${(urutHari(h) + 2) % 7}', 'kali': null});
        await k('jurnal', {'tgl': h, 'teks': 'Hari yang panjang', 'kunci': Server.kunciBaru()});
        await k('hari?tgl=$h', {'nilai': 4, 'fokus': 'Selesaikan laporan'});
        await k('rekaman', {
          'tgl': h, 'nama': 'uji', 'mulai': null, 'selesai': null,
          'baris': [for (var i = 0; i < 300; i++) [8 * 3600 + i * 10, i.isEven ? 'Aku' : 'Budi', 'ucapan nomor $i']],
        });
        await k('setelan', {
          'visi': 'Tenang',
          'tema': {'${urutHari(h)}': {'nama': 'Tema uji', 'tanya': ['Apa yang dipelajari?'], 'minggu': true}},
        });
      }

      Map<String, Widget> semua() => {
        'hari': const HariLayar(), 'kalender': const KalenderLayar(),
        'sehari': KalenderLayar(tgl: hariIniLokal(), sehari: true),
        'evaluasi': const EvaluasiLayar(), 'ringkasan': const RingkasanLayar(),
        'jurnal': const JurnalLayar(), 'kebiasaan': const KebiasaanLayar(),
        'linimasa': const LinimasaLayar(),
        'tugas': const TugasLayar(), 'rekaman': const RekamanLayar(),
        'rekaman hari': RekamanHariLayar(hariIniLokal()),
        'chat': const ChatLayar(), 'pengaturan': const SetelanWebLayar(),
      };
      const tampak = {
        'hari': 'Beli pakan', 'kalender': 'Event', 'sehari': 'Event',
        'evaluasi': 'Tema uji', 'ringkasan': 'Penilaian', 'jurnal': 'Hari yang panjang',
        'linimasa': 'Belum ada rekaman',
        'kebiasaan': 'Olahraga', 'tugas': 'Lapor kandang', 'rekaman': 'Masukkan transkrip',
        'rekaman hari': 'Kejadian', 'chat': 'Riwayat', 'pengaturan': 'Sinkron',
      };

      testWidgets('semua layar tampil, kosong dan berisi, huruf biasa dan besar', (t) async {
        await t.runAsync(mulai);
        // Kabar dari kerangka uji tidak menyebut widget mana yang meluber.
        final asli = FlutterError.onError;
        FlutterError.onError = (d) {
          debugPrint('$d'.split('\n').where((x) => x.contains('.dart:') || x.contains('overflow')).take(4).join('\n'));
          asli?.call(d);
        };
        addTearDown(() => FlutterError.onError = asli);
        final salah = <String>[];
        for (final berisi in [false, true]) {
          if (berisi) await t.runAsync(isi);
          for (final huruf in [1.0, 1.6]) {
            for (final e in semua().entries) {
              await pasang(t, HalamanWeb(e.key, child: e.value), huruf: huruf);
              final galat = t.takeException();
              if (galat != null) salah.add('${e.key} huruf $huruf berisi $berisi: $galat');
              if (berisi) {
                // Kepala bagian ditulis huruf besar semua.
                expect(
                  find.textContaining(RegExp(tampak[e.key]!, caseSensitive: false)),
                  findsWidgets,
                  reason: '${e.key}: ${t.widgetList<Text>(find.byType(Text)).map((x) => x.data).join(' | ')}',
                );
              }
              // Gulir sampai dasar: yang di bawah lipatan ikut digambar.
              if (!e.key.startsWith('kalender') && e.key != 'sehari' && e.key != 'chat') {
                for (var i = 0; i < 6; i++) {
                  await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
                  await t.pump(const Duration(milliseconds: 50));
                }
                final g = t.takeException();
                if (g != null) salah.add('${e.key} digulir, huruf $huruf: $g');
              }
              await t.pumpWidget(const SizedBox());
              await t.pump(const Duration(seconds: 1));
            }
          }
        }
        expect(salah, isEmpty);
        await t.runAsync(selesai);
      });

      // Koordinat di sini karangan.
      const rumah = (-1.2400, 116.8500), warung = (-1.2400, 116.8560), kampus = (-1.2000, 116.8700);

      /// Rumah, jalan ke warung, berkendara ke kampus, tidak terekam, pulang.
      Future<void> isiLokasi(String tgl) async {
        final token = (await Server.kirim('POST', 'perangkat', {'nama': 'HP uji'}, Server.kunciBaru())).teks('token');
        int det(String hm) => DateTime.parse('$tgl $hm:00').millisecondsSinceEpoch ~/ 1000;
        final titik = <List<num>>[];
        void diam(String a, String z, (double, double) p) {
          for (var t = det(a); t <= det(z); t += 120) {
            titik.add([t, p.$1, p.$2, 15]);
          }
        }

        void gerak(String a, String z, (double, double) p, (double, double) q) {
          final n = (det(z) - det(a)) ~/ 60;
          for (var i = 1; i < n; i++) {
            titik.add([det(a) + i * 60, p.$1 + (q.$1 - p.$1) * i / n, p.$2 + (q.$2 - p.$2) * i / n, 15]);
          }
        }

        diam('06:00', '07:00', rumah);
        gerak('07:00', '07:10', rumah, warung);
        diam('07:10', '07:40', warung);
        gerak('07:40', '07:52', warung, kampus);
        diam('07:52', '11:00', kampus);
        titik.add([det('14:00'), -1.3, 116.95, 20]);
        gerak('14:00', '14:20', (-1.3, 116.95), rumah);
        diam('14:20', '15:00', rumah);
        final h = HttpClient();
        final q = await h.postUrl(Uri.parse('${Server.alamat}/api/hp/lokasi'));
        q.headers
          ..set('Authorization', 'Perangkat $token')
          ..set('X-Daily-Record', '1')
          ..set('X-Zona', '${DateTime.now().timeZoneOffset.inMinutes}')
          ..set('Content-Type', 'application/json');
        q.write(jsonEncode({'titik': titik}));
        final j = await q.close();
        expect(j.statusCode, 200, reason: await utf8.decodeStream(j));
        h.close(force: true);
      }

      testWidgets('linimasa: peta dan daftar satu hari, sorot, beri nama, pindah hari', (t) async {
        final minta = <String?>[];
        final gambar = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
        );
        late HttpServer ubin;
        final kemarin = geserTgl(hariIniLokal(), -1);
        await t.runAsync(() async {
          // Simpanan ubin satu untuk seluruh proses; uji sebelumnya sudah
          // membuatnya di folder lain.
          await BuiltInMapCachingProvider.getOrCreateInstance(cacheDirectory: tmp.path)
              .destroy()
              .timeout(const Duration(seconds: 2), onTimeout: () {});
          await mulai();
          ubin = await HttpServer.bind('127.0.0.1', 0);
          ubin.listen((r) {
            minta.add(r.headers.value('user-agent'));
            r.response
              ..headers.contentType = ContentType('image', 'png')
              ..headers.set('cache-control', 'max-age=604800')
              ..add(gambar);
            unawaited(r.response.close());
          });
          Ubin.alamatUji = 'http://127.0.0.1:${ubin.port}/{z}/{x}/{y}.png';
          await isiLokasi(kemarin);
        });
        for (final huruf in [1.0, 1.6]) {
          await pasang(t, HalamanWeb('Linimasa', child: LinimasaLayar(tgl: kemarin)), huruf: huruf);
          expect(t.takeException(), isNull, reason: 'huruf $huruf');
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 1));
        }
        await pasang(t, HalamanWeb('Linimasa', child: LinimasaLayar(tgl: kemarin)));
        await tunggu(t, 6);
        expect(minta, isNotEmpty, reason: 'gambar peta tidak diminta');
        expect(minta.toSet(), {Ubin.agen});
        expect(find.text(Ubin.kredit), findsOneWidget);
        expect(find.textContaining('3 tempat'), findsOneWidget);

        final pin = find.descendant(of: find.byType(MarkerLayer), matching: find.byType(Text));
        expect([for (final w in t.widgetList<Text>(pin)) w.data], ['1', '2', '3'], reason: 'pulang tidak membuat pin kedua');
        final garis = t.widget<PolylineLayer<int>>(find.byType(PolylineLayer<int>)).polylines;
        expect([for (final g in garis) g.hitValue], [1, 3, 5, 6]);
        expect(garis[0].color, C.hijau);
        expect(garis[1].color, C.biru);
        expect(garis[2].color, C.redup);

        // Peta awalnya memuat seluruh hari.
        MapCamera kamera() => MapCamera.of(t.element(pin.first));
        final awal = kamera();
        for (final g in garis) {
          for (final p in g.points) {
            expect(awal.visibleBounds.contains(p), isTrue);
          }
        }
        await t.tap(find.textContaining('Jalan kaki').last);
        await tunggu(t, 3);
        expect(kamera().zoom, greaterThan(awal.zoom), reason: 'peta mendekat ke garis yang diketuk');
        expect(t.widget<PolylineLayer<int>>(find.byType(PolylineLayer<int>)).polylines[0].color, C.utama);

        // Nama diberi sekali, rumah yang didatangi lagi ikut bernama.
        await t.tap(find.byTooltip('Beri nama').first);
        await tunggu(t, 4);
        await t.enterText(find.byType(TextField), 'Rumah uji');
        await t.tap(find.text('Simpan'));
        await tunggu(t, 12);
        await t.pump(const Duration(seconds: 1));
        expect(find.text('Rumah uji', skipOffstage: false), findsNWidgets(2));
        expect(find.byTooltip('Ganti nama', skipOffstage: false), findsNWidgets(2));

        // Ketuk pin: barisnya disorot, petanya tidak bergeser.
        final sebelum = kamera().center;
        await t.tap(pin.at(1));
        await tunggu(t, 6);
        expect(t.takeException(), isNull);
        expect(kamera().center, sebelum);
        final baris = find.ancestor(
          of: find.text('Tanpa nama').first,
          matching: find.byWidgetPredicate((w) => w is Container && w.color != null),
        );
        expect(baris, findsOneWidget, reason: 'warung, singgah kedua, disorot');

        // Tanpa jaringan: hari yang pernah dibuka tetap tampil.
        await t.tap(find.byTooltip('Hari berikutnya'));
        await tunggu(t);
        expect(find.text('Belum ada rekaman'), findsOneWidget);
        expect(t.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_right_rounded), matching: find.byType(IconButton))).onPressed, isNull);
        p.mati = true;
        await t.tap(find.byTooltip('Hari sebelumnya'));
        await tunggu(t, 12);
        expect(find.textContaining('3 tempat'), findsOneWidget);
        expect(find.textContaining('Tidak tersambung'), findsOneWidget);
        p.mati = false;

        // Keluar lalu masuk lagi: peta tampil lagi tanpa galat.
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));

        // Tombol Peta di Hari ini, dan hapus riwayat membuang salinannya.
        await pasang(t, HalamanWeb('Hari', child: HariLayar(tgl: kemarin)));
        await t.scrollUntilVisible(find.text('Peta'), 200, scrollable: find.byType(Scrollable).first);
        await t.tap(find.text('Peta'));
        await tunggu(t, 10);
        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.textContaining('3 tempat'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
        await t.runAsync(() async {
          expect(await Server.bacaSalinan('linimasa?tgl=$kemarin'), isNotNull);
          expect(Directory('${tmp.path}/peta').existsSync(), isTrue, reason: 'ubin disimpan');
          await Server.buangSalinan();
          await Ubin.buang();
          expect(await Server.bacaSalinan('linimasa?tgl=$kemarin'), isNull);
          expect(Directory('${tmp.path}/peta').existsSync(), isFalse);
          await ubin.close(force: true);
          await selesai();
        });
      });

      testWidgets('centang, tambah tugas, dan dialog acara sampai ke server', (t) async {
        await t.runAsync(mulai);
        await t.runAsync(isi);
        await pasang(t, const HalamanWeb('Hari', child: HariLayar()));
        await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
        await t.pump();
        await t.tap(find.bySemanticsLabel('Beli pakan').first);
        await tunggu(t);
        final d = (await t.runAsync(() => Server.kirim('GET', 'tugas')))!;
        expect(d.daftar('selesai').map((x) => x['judul']), contains('Beli pakan'));
        await t.pumpWidget(const SizedBox());

        await pasang(t, const HalamanWeb('Tugas', child: TugasLayar()));
        await t.tap(find.text('Tambah'));
        await tunggu(t, 3);
        await t.enterText(find.byType(TextField).first, 'Dari dialog');
        await t.tap(find.text('Simpan'));
        await tunggu(t);
        expect(find.text('Dari dialog'), findsOneWidget);
        // Galat server tampil di dalam dialognya.
        await t.tap(find.text('Tambah'));
        await tunggu(t, 3);
        await t.tap(find.text('Simpan'));
        await tunggu(t);
        expect(find.byType(AlertDialog), findsOneWidget);
        await t.tap(find.text('Batal'));
        await tunggu(t, 4);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(selesai);
      });

      testWidgets('kolom: penyegaran tidak menimpa web, keluar halaman tetap menyimpan', (t) async {
        final kirim = <String>[];
        Future<void> pakai(String nilai) => t.pumpWidget(
          MaterialApp(home: Material(child: IsianDiam('Visi', nilai, kirim.add))),
        );
        await pakai('lama');
        await pakai('baru dari web');
        expect(find.text('baru dari web'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.pump();
        expect(kirim, isEmpty);
        await pakai('a');
        await t.enterText(find.byType(TextField), 'b');
        await t.pumpWidget(const SizedBox());
        await t.pump();
        expect(kirim, ['b']);
      });

      testWidgets('kalender: ketuk acara, ganti muka, pindah minggu', (t) async {
        await t.runAsync(mulai);
        await t.runAsync(isi);
        await pasang(
          t,
          HalamanWeb('Kalender', child: KalenderLayar(tgl: hariIniLokal(), sehari: true)),
        );
        await t.tap(find.textContaining('Libur').first);
        await tunggu(t, 4);
        expect(find.text('Ubah acara'), findsOneWidget);
        await t.tap(find.text('Batal'));
        await tunggu(t, 4);
        await t.tap(find.text('Catatan'));
        await tunggu(t, 4);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Berikutnya'));
        await tunggu(t);
        await t.tap(find.byTooltip('Tambah'));
        await tunggu(t, 5);
        expect(find.text('Transkrip'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(selesai);
      });

      testWidgets('transkrip panjang: tautan membuka ucapan yang dituju', (t) async {
        await t.runAsync(mulai);
        await t.runAsync(isi);
        final h = hariIniLokal();
        final u = (await t.runAsync(() => Server.kirim('GET', 'rekaman/hari?tgl=$h')))!.daftar('ucapan');
        await pasang(
          t,
          HalamanWeb('Rekaman', child: RekamanHariLayar(h, tuju: u[250].angka('id'))),
        );
        expect(find.textContaining('ucapan nomor 250'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(selesai);
      });

      testWidgets('jurnal: draf bertahan, tersimpan sekali, lalu kosong', (t) async {
        await t.runAsync(mulai);
        await pasang(t, const HalamanWeb('Jurnal', child: JurnalLayar()));
        final kolom = find.descendant(of: find.byType(TulisJurnal), matching: find.byType(TextField));
        await t.enterText(kolom, 'tulisan baru');
        await tunggu(t, 3);
        await t.pumpWidget(const SizedBox());
        await pasang(t, const HalamanWeb('Jurnal', child: JurnalLayar()));
        expect(find.text('tulisan baru'), findsOneWidget);
        await t.tap(find.text('Simpan'));
        await tunggu(t);
        expect(t.widget<TextField>(kolom).controller!.text, isEmpty);
        final d = (await t.runAsync(() => Server.kirim('GET', 'jurnal?lihat=tulisan&hal=1')))!;
        expect(d.daftar('tulisan').single['teks'], 'tulisan baru');
        await t.pumpWidget(const SizedBox());
        await t.runAsync(selesai);
      });

      testWidgets('chat tanpa kunci AI: pesannya masuk, gagalnya dijelaskan', (t) async {
        await t.runAsync(mulai);
        await pasang(t, const HalamanWeb('Chat', child: ChatLayar()));
        // Malam hari servernya membuka dengan pertanyaan harian.
        if (find.text('Baru').evaluate().isNotEmpty) {
          await t.tap(find.text('Baru'));
          await tunggu(t, 5);
        }
        await t.enterText(find.byType(TextField), 'halo');
        await t.pump();
        await t.tap(find.byTooltip('Kirim'));
        await tunggu(t, 30);
        expect(find.text('halo'), findsWidgets);
        expect(find.text('Coba lagi'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(selesai);
      });

      testWidgets('menu: pindah halaman, kembali ke Catatan, blok terhapus di web ditandai', (t) async {
        await t.runAsync(mulai);
        await t.runAsync(() async {
          s.catatan.add(Catatan(judul: 'Punya HP', isi: 'x'));
          await Sinkron.jalankan(s);
          await Server.kirim('DELETE', 'blok/${(await web()).single['id']}');
          await Sinkron.jalankan(s);
          await Store.save(s);
        });
        await pasang(t, AppShell(state: s, onTema: () {}));
        expect(find.byType(CatatanScreen), findsOneWidget);
        expect(find.text('Sudah dihapus di web'), findsOneWidget);
        await t.tap(find.byIcon(Icons.menu_rounded));
        await tunggu(t, 5);
        await t.tap(find.text('Tugas'));
        await tunggu(t);
        expect(find.text('BELUM  0'), findsOneWidget);
        await t.binding.handlePopRoute();
        await tunggu(t, 4);
        expect(find.text('Punya HP'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(selesai);
      });
    });
  });

  testWidgets('belum masuk: halaman web menawarkan masuk, Catatan tetap jalan', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: AppShell(state: AppState(tanggal: hariIniLokal()), onTema: () {}),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Belum ada blok'), findsOneWidget);
    await t.tap(find.byIcon(Icons.menu_rounded));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Kalender'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Masuk ke web'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
