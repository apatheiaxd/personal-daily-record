import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;

import 'models.dart';
import 'rekam.dart';
import 'server.dart';
import 'store.dart';

/// Menyamakan blok Catatan di HP dengan yang di web, dua arah.
///
/// Tiga janji yang dijaga di sini:
/// 1. Tulisan tidak pernah tertimpa diam-diam. Kalau blok yang sama ditulis di
///    dua tempat, tulisan HP jadi blok baru dan yang di web dibiarkan.
/// 2. Yang hilang di satu sisi tidak dihapus di sisi lain, kecuali pemiliknya
///    menekan Hapus di aplikasi ini.
/// 3. Berkas di HP tidak dipindah atau dihapus karena sinkron.

/// Pasangan satu berkas HP dengan berkasnya di web.
class TautanBerkas {
  int? server;
  String kunci;

  /// Isinya sudah sampai seluruhnya.
  bool jadi;

  /// Dihapus di web. Berkas HP-nya tetap, dan tidak dikirim lagi.
  bool hilang;

  /// Dihapus pemiliknya di HP, belum sampai ke web.
  bool hapus;

  /// Alasan server menolaknya, supaya tidak dicoba terus.
  String? tolak;

  TautanBerkas({
    this.server,
    String? kunci,
    this.jadi = false,
    this.hilang = false,
    this.hapus = false,
    this.tolak,
  }) : kunci = kunci ?? Server.kunciBaru();

  Peta toJson() => {
    'server': server,
    'kunci': kunci,
    if (jadi) 'jadi': true,
    if (hilang) 'hilang': true,
    if (hapus) 'hapus': true,
    'tolak': ?tolak,
  };

  factory TautanBerkas.fromJson(Peta j) => TautanBerkas(
    server: j.angka('server'),
    kunci: j['kunci'] as String?,
    jadi: j.ya('jadi'),
    hilang: j.ya('hilang'),
    hapus: j.ya('hapus'),
    tolak: j['tolak'] as String?,
  );
}

/// Berkas yang ada di web tapi belum ada di HP.
class BerkasWeb {
  final int id;
  final String jenis, nama;
  final int ukuran, durasi;
  const BerkasWeb(this.id, this.jenis, this.nama, this.ukuran, this.durasi);

  Peta toJson() => {
    'id': id,
    'jenis': jenis,
    'nama': nama,
    'ukuran': ukuran,
    'durasi': durasi,
  };

  factory BerkasWeb.fromJson(Peta j) => BerkasWeb(
    j.angka('id') ?? 0,
    j.teks('jenis'),
    j.teks('nama'),
    j.angka('ukuran') ?? 0,
    j.angka('durasi') ?? 0,
  );
}

/// Pasangan satu blok HP dengan bloknya di web, dan isi terakhir yang sama di
/// keduanya. Dari situlah diketahui sisi mana yang berubah.
class TautanBlok {
  int? server;
  String kunci;
  int versi;
  String judulHp, judulWeb, isi;
  bool semat;

  /// Dihapus di web; menunggu keputusan pemiliknya.
  bool hilang;

  /// Dihapus pemiliknya di HP, belum sampai ke web.
  bool hapus;
  String? tolak;
  Map<String, TautanBerkas> berkas;
  List<BerkasWeb> web;

  TautanBlok({
    this.server,
    String? kunci,
    this.versi = 0,
    this.judulHp = '',
    this.judulWeb = '',
    this.isi = '',
    this.semat = false,
    this.hilang = false,
    this.hapus = false,
    this.tolak,
    Map<String, TautanBerkas>? berkas,
    List<BerkasWeb>? web,
  }) : kunci = kunci ?? Server.kunciBaru(),
       berkas = berkas ?? {},
       web = web ?? [];

  Peta toJson() => {
    'server': server,
    'kunci': kunci,
    'versi': versi,
    'judulHp': judulHp,
    'judulWeb': judulWeb,
    'isi': isi,
    'semat': semat,
    if (hilang) 'hilang': true,
    if (hapus) 'hapus': true,
    'tolak': ?tolak,
    'berkas': berkas.map((k, v) => MapEntry(k, v.toJson())),
    'web': [for (final b in web) b.toJson()],
  };

  factory TautanBlok.fromJson(Peta j) => TautanBlok(
    server: j.angka('server'),
    kunci: j['kunci'] as String?,
    versi: j.angka('versi') ?? 0,
    judulHp: j.teks('judulHp'),
    judulWeb: j.teks('judulWeb'),
    isi: j.teks('isi'),
    semat: j.ya('semat'),
    hilang: j.ya('hilang'),
    hapus: j.ya('hapus'),
    tolak: j['tolak'] as String?,
    berkas: {
      for (final e in (j.peta('berkas') ?? const {}).entries)
        if (e.value is Map) e.key: TautanBerkas.fromJson(Peta.from(e.value as Map)),
    },
    web: [for (final b in j.daftar('web')) BerkasWeb.fromJson(b)],
  );
}

class KeadaanSinkron {
  final bool jalan;

  /// Yang sedang dikirim, mis. "Mengirim 2026-12-31 09.05.07 (40%)".
  final String? sedang;

  /// Alasan sinkron terakhir berhenti, atau null kalau tuntas.
  final String? galat;
  final DateTime? terakhir;

  /// Berkas yang menunggu Wi-Fi.
  final int tungguWifi;

  const KeadaanSinkron({
    this.jalan = false,
    this.sedang,
    this.galat,
    this.terakhir,
    this.tungguWifi = 0,
  });
}

class Sinkron {
  static const _ch = MethodChannel('workspace/native');
  static final keadaan = ValueNotifier(const KeadaanSinkron());

  /// Bertambah tiap sinkron mengubah daftar blok di HP.
  static final berubah = ValueNotifier(0);

  /// Blok yang sedang dibuka di editor: isinya tidak disentuh dulu.
  static final dibuka = <String>{};

  static Map<String, TautanBlok> _peta = {};
  static String? _petaMilik;
  static AppState? _state;
  static Timer? _tunda;
  static Future<void>? _jalan;
  static bool _sendiri = false, _ulangi = false;

  static const _potong = 512 * 1024;

  static TautanBlok? tautan(String idCatatan) => _peta[idCatatan];

  /// Dipanggil sekali saat aplikasi mulai.
  static Future<void> pasang(AppState s) async {
    _state = s;
    await _muatPeta();
    Store.sesudahSimpan = () {
      if (!_sendiri) minta();
    };
    minta(segera: true);
  }

  @visibleForTesting
  static void lepas() {
    _tunda?.cancel();
    _tunda = null;
    _state = null;
    _jalan = null;
    _ulangi = false;
    _peta = {};
    _petaMilik = null;
    dibuka.clear();
    Store.sesudahSimpan = null;
    keadaan.value = const KeadaanSinkron();
  }

  static bool get hanyaWifi => Ingatan.baca('berkasSeluler') != '1';

  static Future<void> aturWifi(bool hanya) async {
    await Ingatan.tulis('berkasSeluler', hanya ? null : '1');
    minta(segera: true);
  }

  /// Jadwalkan sinkron. Ditahan sebentar supaya beberapa ketukan beruntun
  /// jadi satu kiriman.
  static void minta({bool segera = false}) {
    final s = _state;
    if (s == null || !Server.masuk) return;
    _tunda?.cancel();
    _tunda = Timer(
      segera ? Duration.zero : const Duration(seconds: 3),
      () => unawaited(jalankan(s)),
    );
  }

  static Future<void> jalankan(AppState s) {
    final ada = _jalan;
    if (ada != null) {
      _ulangi = true;
      return ada;
    }
    return _jalan = _satuPutaran(s).whenComplete(() {
      _jalan = null;
      if (_ulangi) {
        _ulangi = false;
        minta();
      } else if (_state != null && Server.masuk && !(_tunda?.isActive ?? false)) {
        // Selama aplikasinya di depan, perubahan dari web ikut disusul. Di
        // belakang tidak: perekam lokasi menahan prosesnya tetap hidup, dan
        // menanyai server terus-menerus hanya menghabiskan baterai.
        _tunda = Timer(Duration(minutes: keadaan.value.galat == null ? 5 : 1), () {
          if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
            unawaited(jalankan(s));
          }
        });
      }
    });
  }

  // ── keputusan pemilik ───────────────────────────────────────────────────

  static Future<void> tandaiHapusBlok(String id) async {
    final t = _peta[id];
    if (t == null) return;
    if (t.server == null || t.hilang) {
      _peta.remove(id);
    } else {
      t.hapus = true;
    }
    await _simpanPeta();
  }

  static Future<void> tandaiHapusBerkas(String idCatatan, String idBerkas) async {
    final t = _peta[idCatatan];
    final b = t?.berkas[idBerkas];
    if (t == null || b == null) return;
    if (b.server == null || b.hilang) {
      t.berkas.remove(idBerkas);
    } else {
      b.hapus = true;
    }
    await _simpanPeta();
  }

  /// Blok yang dihapus di web dikirim lagi sebagai blok baru.
  static Future<void> kirimLagi(String id) async {
    _peta.remove(id);
    await _simpanPeta();
    minta(segera: true);
  }

  // ── peta tautan ─────────────────────────────────────────────────────────

  static Future<File> _berkasPeta() async =>
      File('${(await Server.folder()).path}/blok-'
          '${Uri.parse(Server.alamat).host}.json');

  static Future<void> _muatPeta() async {
    if (_petaMilik == Server.alamat) return;
    _petaMilik = Server.alamat;
    _peta = {};
    try {
      final f = await _berkasPeta();
      if (await f.exists()) {
        final j = Peta.from(jsonDecode(await f.readAsString()) as Map);
        _peta = {
          for (final e in j.entries) e.key: TautanBlok.fromJson(Peta.from(e.value as Map)),
        };
      }
    } catch (_) {}
  }

  static Future<void> _tulisPeta = Future.value();

  static Future<void> _simpanPeta() {
    final isi = jsonEncode(_peta.map((k, v) => MapEntry(k, v.toJson())));
    return _tulisPeta = _tulisPeta.then((_) async {
      try {
        final f = await _berkasPeta();
        final t = File('${f.path}.tmp');
        await t.writeAsString(isi, flush: true);
        await t.rename(f.path);
      } catch (_) {}
    });
  }

  static Future<void> _simpanState(AppState s) async {
    _sendiri = true;
    try {
      await Store.save(s);
    } finally {
      _sendiri = false;
    }
    berubah.value++;
  }

  // ── satu putaran ────────────────────────────────────────────────────────

  static void _kabar({String? sedang}) => keadaan.value = KeadaanSinkron(
    jalan: true,
    sedang: sedang,
    terakhir: keadaan.value.terakhir,
  );

  static Future<void> _satuPutaran(AppState s) async {
    if (!Server.masuk || !Store.penyimpananSehat) return;
    _kabar();
    String? galat;
    var tungguWifi = 0;
    try {
      await _muatPeta();
      await Server.kirimAntre();
      final sibuk = {...dibuka, if (await Rekam.jalan()) ?(await Store.bacaTandaRekam())?.blokId};
      final web = {
        for (final b in (await Server.kirim('GET', 'blok')).daftar('blok')) b.angka('id')!: b,
      };
      await _kirimHapusan(s, web);
      _cocokkan(s, web);
      await _tarikBaru(s, web);
      for (final c in [...s.catatan]..sort((a, b) => a.createdAt.compareTo(b.createdAt))) {
        if (sibuk.contains(c.id) || dibuka.contains(c.id)) continue;
        try {
          await _samakan(s, c, web);
        } on GalatServer catch (e) {
          if (e.sementara) rethrow;
          _peta[c.id]?.tolak = e.pesan;
          await _simpanPeta();
        }
      }
      tungguWifi = await _kirimBerkas(s);
      final d = {for (final t in _peta.values) ?t.tolak}.toList();
      if (d.isNotEmpty) galat = d.first;
    } on GalatServer catch (e) {
      galat = e.pesan;
    } catch (_) {
      galat = 'Sinkronnya terhenti. Akan dicoba lagi.';
    }
    keadaan.value = KeadaanSinkron(
      galat: galat,
      terakhir: galat == null ? DateTime.now() : keadaan.value.terakhir,
      tungguWifi: tungguWifi,
    );
  }

  static String _rata(String s) => s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  /// Bentuk judul yang disimpan server.
  static String _judulKirim(String s) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 120 ? t.substring(0, 120).trimRight() : t;
  }

  /// Hapusan yang ditekan di HP. Blok yang lenyap dengan cara lain (cadangan
  /// lama dipulihkan, folder dihapus lewat pengelola berkas) hanya dilepas
  /// tautannya: ia ditarik lagi dari web.
  static Future<void> _kirimHapusan(AppState s, Map<int, Peta> web) async {
    final ada = {for (final c in s.catatan) c.id};
    for (final e in [..._peta.entries]) {
      final t = e.value;
      if (t.hapus) {
        try {
          await Server.kirim('DELETE', 'blok/${t.server}');
        } on GalatServer catch (g) {
          if (g.http != 404) rethrow;
        }
        web.remove(t.server);
        _peta.remove(e.key);
        await _simpanPeta();
      } else if (!ada.contains(e.key)) {
        _peta.remove(e.key);
        await _simpanPeta();
      }
    }
  }

  /// Blok HP yang belum bertautan tapi sama persis dengan satu blok web (mis.
  /// sesudah pasang ulang lalu cadangannya dipulihkan) disambung, bukan
  /// digandakan.
  static void _cocokkan(AppState s, Map<int, Peta> web) {
    final terpakai = {for (final t in _peta.values) ?t.server};
    for (final c in s.catatan) {
      if (_peta.containsKey(c.id)) continue;
      final r = web.values
          .where(
            (b) =>
                !terpakai.contains(b.angka('id')) &&
                b.teks('judul') == _judulKirim(c.judul) &&
                b.teks('isi') == _rata(c.isi),
          )
          .firstOrNull;
      if (r == null) continue;
      terpakai.add(r.angka('id')!);
      final t = _peta[c.id] = _dariWeb(r, c);
      for (final b in _berkasWeb(r)) {
        final id = _berkasHp(c)
            .where((x) => x.jenis == b.jenis && x.nama == b.nama && !t.berkas.containsKey(x.id))
            .firstOrNull
            ?.id;
        if (id != null) t.berkas[id] = TautanBerkas(server: b.id, jadi: true);
      }
    }
  }

  static TautanBlok _dariWeb(Peta r, Catatan c) => TautanBlok(
    server: r.angka('id'),
    versi: r.angka('versi') ?? 0,
    judulHp: c.judul,
    judulWeb: r.teks('judul'),
    isi: r.teks('isi'),
    semat: r.ya('semat'),
  );

  static Future<void> _tarikBaru(AppState s, Map<int, Peta> web) async {
    final terpakai = {for (final t in _peta.values) ?t.server};
    var n = 0;
    for (final r in web.values) {
      if (terpakai.contains(r.angka('id'))) continue;
      // Pembuatan yang jawabannya hilang di jalan diulang dengan kunci yang
      // sama, jadi ia bukan blok asing: tunggu sampai kuncinya dijawab.
      if (_peta.values.any((t) => t.server == null)) break;
      final ubah = r.angka('ubah') ?? DateTime.now().millisecondsSinceEpoch;
      final c = Catatan(
        judul: r.teks('judul'),
        isi: r.teks('isi'),
        semat: r.ya('semat'),
        createdAt: ubah,
        ubahAt: ubah,
      );
      final unik = Store.namaBlokUnik(s, c.tajuk);
      if (unik != c.tajuk) c.judul = unik;
      await Store.tulisCatatanTxt(c);
      s.catatan.add(c);
      _peta[c.id] = _dariWeb(r, c);
      n++;
    }
    if (n > 0) await _simpanState(s);
    await _simpanPeta();
  }

  static Future<void> _samakan(AppState s, Catatan c, Map<int, Peta> web) async {
    var t = _peta[c.id];
    // versi 0 = bloknya sudah dibuat di web, tapi isinya belum pasti sampai.
    // Isi web yang sudah lain berarti ada yang menulis di sana lebih dulu, dan
    // itu diselesaikan seperti tulisan di dua tempat.
    final setengah = t?.versi == 0 ? web[t?.server] : null;
    final lain = setengah != null &&
        setengah.teks('isi').isNotEmpty &&
        setengah.teks('isi') != _rata(c.isi);
    if (t == null || t.server == null || (setengah != null && !lain)) {
      if (t == null && c.kosong) return;
      t ??= _peta[c.id] = TautanBlok();
      // Kuncinya disimpan sebelum dikirim: jawaban yang hilang di jalan tidak
      // boleh melahirkan dua blok.
      await _simpanPeta();
      final id =
          t.server ?? (await Server.kirim('POST', 'blok', const {}, t.kunci)).angka('id');
      if (id == null) throw const GalatServer('Jawaban server tidak dikenali.', 500);
      t.server = id;
      await _simpanPeta();
      final judul = _judulKirim(c.judul), isi = _rata(c.isi), asli = c.judul;
      final v = await Server.kirim('POST', 'blok/$id', {'judul': judul, 'isi': isi});
      t
        ..versi = v.angka('versi') ?? 1
        ..judulHp = asli
        ..judulWeb = judul
        ..isi = isi
        ..tolak = null;
      if (c.semat) {
        await Server.kirim('POST', 'blok/$id/semat', {'ya': true});
        t.semat = true;
      }
      await _simpanPeta();
      return;
    }

    final r = web[t.server];
    if (r == null) {
      if (!t.hilang) {
        t.hilang = true;
        await _simpanPeta();
        berubah.value++;
      }
      return;
    }
    t.hilang = false;

    final judulWeb = r.teks('judul'), isiWeb = r.teks('isi'), isiHp = _rata(c.isi);
    final jHp = c.judul != t.judulHp, jWeb = judulWeb != t.judulWeb;
    final iHp = isiHp != t.isi, iWeb = isiWeb != t.isi;

    var ubahHp = false;
    if (jWeb || (iWeb && isiWeb != isiHp)) {
      if (iHp && iWeb && isiHp != isiWeb) {
        // Ditulis di dua tempat: tulisan HP disimpan sebagai blok baru.
        final salin = Catatan(isi: c.isi, judul: '${c.tajuk} (HP)');
        salin.judul = Store.namaBlokUnik(s, salin.judul);
        await Store.tulisCatatanTxt(salin);
        s.catatan.add(salin);
        // Blok barunya dikirim di putaran berikutnya.
        _ulangi = true;
      }
      final lama = c.tajuk;
      if (jWeb) c.judul = judulWeb;
      if (iWeb) c.isi = isiWeb;
      c.ubahAt = r.angka('ubah') ?? c.ubahAt;
      await Store.rapikanNamaBlok(s, c, lama);
      await Store.tulisCatatanTxt(c);
      if (jWeb) t.judulHp = c.judul;
      ubahHp = true;
    }
    final sematWeb = r.ya('semat');
    if (sematWeb != t.semat && c.semat == t.semat) {
      c.semat = sematWeb;
      ubahHp = true;
    }
    // Dicatat sebelum menyimpan: isi HP dan web sudah sama sampai di sini.
    t
      ..versi = r.angka('versi') ?? t.versi
      ..judulWeb = judulWeb
      ..isi = isiWeb;
    if (ubahHp) await _simpanState(s);

    if ((jHp && !jWeb) || (iHp && !iWeb)) {
      final asli = c.judul;
      // Judul yang hanya berbeda karena akhiran " (2)" di HP tidak dikirim.
      final judul = jHp && !jWeb ? _judulKirim(asli) : judulWeb, isi = _rata(c.isi);
      final v = await Server.kirim('POST', 'blok/${t.server}', {
        'judul': judul,
        'isi': isi,
        'versi': t.versi,
      });
      t
        ..versi = v.angka('versi') ?? t.versi
        ..judulHp = asli
        ..judulWeb = judul
        ..isi = isi;
    }
    if (c.semat != sematWeb) {
      final ya = c.semat;
      await Server.kirim('POST', 'blok/${t.server}/semat', {'ya': ya});
      t.semat = ya;
    } else {
      t.semat = sematWeb;
    }
    t.tolak = null;

    // Berkas: yang dihapus di web ditandai, yang baru di web didaftar.
    final diWeb = _berkasWeb(r);
    final idWeb = {for (final b in diWeb) b.id};
    final hp = {for (final b in _berkasHp(c)) b.id};
    t.berkas.removeWhere((id, b) => !hp.contains(id) && !b.hapus);
    for (final b in t.berkas.values) {
      if (b.jadi && !b.hapus) b.hilang = !idWeb.contains(b.server);
    }
    final kenal = {for (final b in t.berkas.values) ?b.server};
    final baru = [for (final b in diWeb) if (!kenal.contains(b.id)) b];
    if (jsonEncode(baru) != jsonEncode(t.web)) {
      t.web = baru;
      berubah.value++;
    }
    await _simpanPeta();
  }

  // ── berkas ──────────────────────────────────────────────────────────────

  static List<BerkasWeb> _berkasWeb(Peta r) => [
    for (final j in const ['rekaman', 'foto', 'dokumen'])
      for (final b in r.daftar(j))
        BerkasWeb(b.angka('id')!, j, b.teks('nama'), b.angka('ukuran') ?? 0, b.angka('durasi') ?? 0),
  ];

  static List<({String id, String jenis, String nama, String jalur, int durasi})> _berkasHp(
    Catatan c,
  ) => [
    for (final r in c.rekaman)
      (id: r.id, jenis: 'rekaman', nama: r.nama, jalur: r.berkas, durasi: r.durasiMs),
    for (final f in c.foto) (id: f.id, jenis: 'foto', nama: f.nama, jalur: f.berkas, durasi: 0),
    for (final l in c.lampiran)
      (id: l.id, jenis: 'dokumen', nama: l.nama, jalur: l.berkas, durasi: 0),
  ];

  static const _tipe = {
    'rekaman': {
      'm4a': 'audio/mp4',
      'mp4': 'audio/mp4',
      'mp3': 'audio/mpeg',
      'wav': 'audio/wav',
      'ogg': 'audio/ogg',
      'opus': 'audio/ogg',
      'webm': 'audio/webm',
    },
    'foto': {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'heic': 'image/heic',
      'heif': 'image/heif',
      'avif': 'image/avif',
    },
    'dokumen': {'pdf': 'application/pdf'},
  };

  static String _akhiran(String jalur) {
    final n = jalur.split(RegExp(r'[\\/]')).last;
    final i = n.lastIndexOf('.');
    return i <= 0 ? '' : n.substring(i + 1).toLowerCase();
  }

  static Future<bool> _bayar() async {
    try {
      return await _ch.invokeMethod<bool>('jaringanBerbayar') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Hapusan berkas lalu kiriman berkas. Mengembalikan jumlah berkas yang
  /// ditahan karena menunggu Wi-Fi.
  static Future<int> _kirimBerkas(AppState s) async {
    for (final t in _peta.values) {
      for (final e in [...t.berkas.entries]) {
        if (!e.value.hapus) continue;
        try {
          await Server.kirim('DELETE', 'berkas/${e.value.server}');
        } on GalatServer catch (g) {
          if (g.http != 404) rethrow;
        }
        t.berkas.remove(e.key);
        await _simpanPeta();
      }
    }

    var tahan = 0;
    for (final c in [...s.catatan]) {
      final t = _peta[c.id];
      if (t == null || t.server == null || t.hilang || t.hapus) continue;
      for (final b in _berkasHp(c)) {
        final ada = t.berkas[b.id];
        if (ada != null && (ada.jadi || ada.hilang || ada.hapus || ada.tolak != null)) continue;
        final f = File(b.jalur);
        if (!await f.exists() || await f.length() == 0) continue;
        if (hanyaWifi && await _bayar()) {
          tahan++;
          continue;
        }
        final x = t.berkas[b.id] ??= TautanBerkas();
        try {
          await _kirimSatu(t, x, b, f);
        } on GalatServer catch (e) {
          if (e.sementara) rethrow;
          x.tolak = e.pesan;
          t.tolak = '${b.nama}: ${e.pesan}';
        }
        await _simpanPeta();
        berubah.value++;
      }
    }
    return tahan;
  }

  static Future<void> _kirimSatu(
    TautanBlok t,
    TautanBerkas x,
    ({String id, String jenis, String nama, String jalur, int durasi}) b,
    File f,
  ) async {
    final ukuran = await f.length();
    var masuk = 0;
    if (x.server != null) {
      // Tanyakan sampai mana kiriman yang lalu. Yang sudah disapu server
      // didaftarkan ulang.
      try {
        masuk = (await Server.kirimMentah('berkas/${x.server}/potong?mulai=0', const [])).angka(
              'masuk',
            ) ??
            0;
      } on GalatServer catch (e) {
        if (e.http != 404) rethrow;
        x
          ..server = null
          ..kunci = Server.kunciBaru();
      }
    }
    if (x.server == null) {
      final a = _akhiran(b.jalur);
      final tipe = _tipe[b.jenis]![a];
      // Bentuk yang tidak bisa diputar atau ditampilkan web tetap sampai,
      // sebagai dokumen.
      final jenis = tipe == null ? 'dokumen' : b.jenis;
      await _simpanPeta();
      x.server = (await Server.kirim('POST', 'blok/${t.server}/berkas', {
        'jenis': jenis,
        'nama': jenis == 'dokumen' && b.jenis != 'dokumen' ? '${b.nama}.$a' : b.nama,
        'tipe': tipe ?? '',
        'ukuran': ukuran,
      }, x.kunci)).angka('id');
      if (x.server == null) throw const GalatServer('Jawaban server tidak dikenali.', 500);
      await _simpanPeta();
    }
    final r = await f.open();
    try {
      while (masuk < ukuran) {
        _kabar(sedang: 'Mengirim ${b.nama} (${masuk * 100 ~/ ukuran}%)');
        await r.setPosition(masuk);
        final j = await Server.kirimMentah(
          'berkas/${x.server}/potong?mulai=$masuk&durasi=${b.durasi}',
          await r.read(_potong),
        );
        final baru = j.angka('masuk');
        if (baru == null || (j.ya('cocok') && baru <= masuk) || baru > ukuran) {
          throw GalatServer('${b.nama} tidak bisa dikirim.', 422);
        }
        masuk = baru;
      }
    } finally {
      await r.close();
    }
    x.jadi = true;
    if (b.jenis == 'foto') {
      try {
        final m = await _ch.invokeMethod<Uint8List>('fotoMini', {'jalur': b.jalur});
        if (m != null) await Server.kirimMentah('berkas/${x.server}/mini', m);
      } catch (_) {
        // Pratinjau hanya pelengkap: fotonya sendiri sudah sampai.
      }
    }
    _kabar();
  }

  /// Ambil satu berkas dari web ke folder bloknya di HP.
  static Future<void> ambil(
    AppState s,
    Catatan c,
    BerkasWeb b, {
    void Function(double)? maju,
  }) async {
    final paruh = File('${(await Server.folder()).path}/unduh-${b.id}');
    final namaWeb = await Server.unduh(
      b.id,
      paruh,
      maju: (m, d) => maju?.call(d <= 0 ? 0 : m / d),
    );
    final a = _akhiran(namaWeb.isEmpty ? b.nama : namaWeb);
    final folder = await Store.folderCatatan(c.tajuk);
    await Directory(folder).create(recursive: true);
    final penuh = Rekam.bersih(b.jenis == 'dokumen' || a.isEmpty ? b.nama : '${b.nama}.$a');
    final i = penuh.lastIndexOf('.');
    final pangkal = i > 0 ? penuh.substring(0, i) : penuh, ekor = i > 0 ? penuh.substring(i) : '';
    var tujuan = File('$folder/$penuh');
    for (var n = 2; await tujuan.exists(); n++) {
      tujuan = File('$folder/$pangkal ($n)$ekor');
    }
    try {
      await paruh.rename(tujuan.path);
    } on FileSystemException {
      // Folder internal dan penyimpanan luar bisa berbeda partisi.
      await paruh.copy(tujuan.path);
      await paruh.delete();
    }
    final String id;
    switch (b.jenis) {
      case 'rekaman':
        final r = Rekaman(nama: b.nama, berkas: tujuan.path, durasiMs: b.durasi);
        c.rekaman.add(r);
        id = r.id;
      case 'foto':
        final f = Foto(nama: b.nama, berkas: tujuan.path);
        c.foto.add(f);
        id = f.id;
      default:
        final l = Lampiran(
          nama: tujuan.uri.pathSegments.last,
          berkas: tujuan.path,
          ukuran: await tujuan.length(),
        );
        c.lampiran.add(l);
        id = l.id;
    }
    final t = _peta[c.id];
    if (t != null) {
      t.berkas[id] = TautanBerkas(server: b.id, jadi: true);
      t.web = [for (final x in t.web) if (x.id != b.id) x];
    }
    await _simpanState(s);
    await _simpanPeta();
  }
}
