import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' show Client;
import 'package:http/retry.dart' show RetryClient;
import 'package:latlong2/latlong.dart' show LatLng;

import '../../server.dart';
import '../../theme.dart';
import '../../ubin.dart';
import 'hari.dart' show namaiTempat;
import 'umum.dart';

/// Linimasa: satu hari di peta dan sebagai daftar, atau semua tempat yang
/// pernah disinggahi beserta kapan saja.
///
/// Hitungannya milik server (`GET linimasa` dan `linimasa/tempat`); layar ini
/// hanya menggambar.

String jarakTeks(num m) =>
    m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km';

String lamaTeks(int m) => m < 60
    ? '$m mnt'
    : m % 60 == 0
    ? '${m ~/ 60} jam'
    : '${m ~/ 60} jam ${m % 60} mnt';

const _kBulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', //
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

/// Nama hari, jam, tanggal, bulan, tahun. Yang melewati tengah malam menyebut
/// kedua harinya.
String kapanTeks(Peta k) {
  String hari(String t) => kHari[bacaTgl(t).weekday % 7];
  String tanggal(String t) {
    final d = bacaTgl(t);
    return '${d.day} ${_kBulan[d.month - 1]} ${d.year}';
  }

  final a = k.teks('tgl'), z = k.teks('tglSampai');
  final dari = titik(k['jam']), sampai = titik(k['sampai']);
  return a == z
      ? '${hari(a)}, $dari sampai $sampai, ${tanggal(a)}'
      : '${hari(a)}, $dari, ${tanggal(a)} sampai ${hari(z)}, $sampai, ${tanggal(z)}';
}

/// Satu nomor per tempat: pulang ke tempat yang sama tidak membuat pin kedua.
/// Server yang menentukan mana tempat yang sama (`kunci`); jaraknya dipakai
/// kalau ia tidak tahu. Null untuk yang bukan singgah.
List<({int n, bool baru})?> nomoriTempat(List<Peta> urutan) {
  final tempat = <Peta>[];
  return [
    for (final x in urutan)
      if (x['jenis'] != 'singgah')
        null
      else
        () {
          final k = tempat.indexWhere(
            (t) => t.ada('kunci') && x.ada('kunci')
                ? t['kunci'] == x['kunci']
                : _dekat(_titik(t), _titik(x)),
          );
          if (k >= 0) return (n: k + 1, baru: false);
          tempat.add(x);
          return (n: tempat.length, baru: true);
        }(),
  ];
}

LatLng _titik(Peta x) =>
    LatLng((x['lat'] as num).toDouble(), (x['lon'] as num).toDouble());

bool _dekat(LatLng a, LatLng b) {
  final y = (a.latitude - b.latitude) * 111320;
  final x = (a.longitude - b.longitude) * 111320 * cos(b.latitude * pi / 180);
  return sqrt(x * x + y * y) <= 150;
}

List<LatLng> _garis(Peta x) => [
  for (final p in (x['garis'] as List? ?? const []).cast<List<Object?>>())
    LatLng((p[0]! as num).toDouble(), (p[1]! as num).toDouble()),
];

/// Jenis perjalanan seperti di Timeline Google Maps.
const _kTipe = <String, (IconData, String)>{
  'WALKING': (Icons.directions_walk_rounded, 'Jalan kaki'),
  'RUNNING': (Icons.directions_run_rounded, 'Lari'),
  'MOTORCYCLING': (Icons.two_wheeler_rounded, 'Naik motor'),
  'IN_PASSENGER_VEHICLE': (Icons.directions_car_filled_outlined, 'Naik mobil'),
  'CYCLING': (Icons.pedal_bike_rounded, 'Bersepeda'),
  'IN_BUS': (Icons.directions_bus_outlined, 'Naik bus'),
  'IN_TRAIN': (Icons.train_outlined, 'Naik kereta'),
  'IN_SUBWAY': (Icons.subway_outlined, 'Naik kereta bawah tanah'),
  'IN_TRAM': (Icons.tram_outlined, 'Naik trem'),
  'IN_FERRY': (Icons.directions_boat_outlined, 'Naik feri'),
  'FLYING': (Icons.flight_rounded, 'Naik pesawat'),
};

(IconData, String) jenisPerjalanan(Peta x) => x['jenis'] == 'kosong'
    ? (Icons.more_vert_rounded, 'Tidak terekam')
    : _kTipe[x['tipe']] ??
          (x['moda'] == 'jalan'
              ? _kTipe['WALKING']!
              : (Icons.directions_car_filled_outlined, 'Berkendara'));

/// Pin yang cukup berjauhan untuk dibaca pada [zoom]. Urutannya prioritas: yang
/// di depan menang, sisanya muncul saat petanya didekatkan.
List<int> pinTerbaca(List<LatLng> titik, double zoom, {double jarak = 22}) {
  const crs = Epsg3857();
  final kotak = <(int, int), List<Offset>>{}, hasil = <int>[];
  for (final (i, t) in titik.indexed) {
    final p = crs.latLngToOffset(t, zoom);
    final kx = (p.dx / jarak).floor(), ky = (p.dy / jarak).floor();
    var muat = true;
    for (var x = kx - 1; muat && x <= kx + 1; x++) {
      for (var y = ky - 1; muat && y <= ky + 1; y++) {
        muat = !(kotak[(x, y)] ?? const []).any((q) => (q - p).distance < jarak);
      }
    }
    if (!muat) continue;
    (kotak[(kx, ky)] ??= []).add(p);
    hasil.add(i);
  }
  return hasil;
}

class LinimasaLayar extends StatefulWidget {
  final String? tgl;
  const LinimasaLayar({super.key, this.tgl});

  @override
  State<LinimasaLayar> createState() => _LinimasaLayarState();
}

class _LinimasaLayarState extends State<LinimasaLayar> {
  late String? _tgl = widget.tgl;

  /// Yang tampil: semua tempat, atau satu hari.
  bool _tempat = false;

  /// Tempat yang daftar kunjungannya sedang dibuka.
  final _terbuka = <String>{};
  final _peta = MapController();
  final _gulir = ScrollController();
  final _klien = RetryClient(Client());
  final _kena = ValueNotifier<LayerHitResult<int>?>(null);
  TileProvider? _ubin;
  bool _siap = false;

  /// Yang terakhir dipaskan ke peta. Penyegaran hal yang sama tidak
  /// menggeser peta yang sedang dilihat.
  String? _dipas;
  int? _pilih;
  List<GlobalKey> _kunci = [];

  @override
  void initState() {
    super.initState();
    unawaited(
      Ubin.penyedia(_klien).then((u) {
        if (mounted) setState(() => _ubin = u);
      }),
    );
  }

  @override
  void dispose() {
    _peta.dispose();
    _gulir.dispose();
    _kena.dispose();
    _klien.close();
    super.dispose();
  }

  void _pas(List<LatLng> p, {double tepi = 34, double maks = 17}) {
    if (p.isEmpty || !_siap) return;
    // Satu titik tidak punya luas untuk dipaskan.
    if (p.every((x) => x == p.first)) {
      _peta.move(p.first, min(maks, 16));
    } else {
      _peta.fitCamera(
        CameraFit.coordinates(coordinates: p, padding: EdgeInsets.all(tepi), maxZoom: maks),
      );
    }
  }

  /// Dari peta: barisnya digulirkan. Dari daftar: petanya yang bergerak.
  void _sorot(List<Peta> isi, int i, {bool dariPeta = false}) {
    setState(() => _pilih = i);
    if (dariPeta && _tempat) {
      unawaited(_gulirKe(isi, i));
      return;
    }
    if (dariPeta) {
      final c = _kunci[i].currentContext;
      if (c != null) {
        unawaited(Scrollable.ensureVisible(c, alignment: .3, duration: Gerak.sedang));
      }
      return;
    }
    final x = isi[i];
    if (!_siap) return;
    if (_tempat || x['jenis'] == 'singgah') {
      _peta.move(_titik(x), max(_peta.camera.zoom, 16));
    } else {
      _pas(_garis(x), tepi: 40);
    }
  }

  /// Daftar tempat hanya membangun baris yang terlihat, jadi yang jauh belum
  /// punya letak. Lompat ke perkiraannya, lalu perbaiki dari baris terdekat
  /// yang sudah dibangun.
  Future<void> _gulirKe(List<Peta> tempat, int i) async {
    for (var kali = 0; kali < 12 && mounted && _gulir.hasClients; kali++) {
      final c = _kunci[i].currentContext;
      if (c != null && c.mounted) {
        await Scrollable.ensureVisible(c, alignment: .3, duration: Gerak.sedang);
        return;
      }
      final ada = [
        for (var k = 0; k < _kunci.length; k++)
          if (_kunci[k].currentContext != null) k,
      ];
      final p = _gulir.position;
      final tinggi = ada.isEmpty ? 50.0 : _kunci[ada.first].currentContext!.size!.height;
      final dari = ada.isEmpty ? 0 : (i < ada.first ? ada.first : ada.last);
      // Kunjungan yang sedang dibuka di antaranya ikut memakan tempat.
      final sela = [
        for (var k = min(i, dari); k < max(i, dari); k++)
          if (_terbuka.contains('${tempat[k]['id']}')) tempat[k].angka('n') ?? 0,
      ].fold<int>(0, (a, b) => a + b);
      final geser = ((i - dari).abs() * tinggi + sela * 58.0) * (i < dari ? -1 : 1);
      p.jumpTo((p.pixels + geser).clamp(p.minScrollExtent, p.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  void _ganti(bool tempat, {String? tgl}) => setState(() {
    if (tgl != null) _tgl = tgl;
    _tempat = tempat;
    _siap = false;
    _dipas = null;
    _pilih = null;
  });

  /// Sesuaikan kunci baris dan letak peta dengan [isi] yang baru dimuat.
  void _siapkan(List<Peta> isi, String nama, List<LatLng> semua) {
    if (_kunci.length != isi.length) {
      _kunci = [for (final _ in isi) GlobalKey()];
      _pilih = null;
    }
    if (_siap && _dipas != nama) {
      _dipas = nama;
      _pilih = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pas(semua);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Muat(
    // Kuncinya memisahkan dua tampilan: data yang satu tidak pernah sempat
    // digambar oleh yang lain.
    key: ValueKey(_tempat),
    jalur: _tempat
        ? 'linimasa/tempat'
        : _tgl == null
        ? 'linimasa'
        : 'linimasa?tgl=$_tgl',
    penuh: (c, d, m) {
      final Widget peta, daftar;
      if (_tempat) {
        final tempat = d.daftar('tempat');
        final letak = [for (final x in tempat) _titik(x)];
        _siapkan(tempat, 'tempat', letak);
        peta = _gambarPeta(
          tempat,
          const [],
          _PinTempat(
            letak,
            _pilih,
            (i) => _tanda(tempat, i, tempat[i], i + 1, _pilih == i),
          ),
        );
        daftar = _daftarTempat(tempat, m);
      } else {
        final urutan = d.daftar('urutan'), nomor = nomoriTempat(urutan);
        final terpilih = _pilih == null || _pilih! >= nomor.length ? null : nomor[_pilih!]?.n;
        _siapkan(urutan, d.teks('tgl'), _semua(urutan));
        peta = _gambarPeta(
          urutan,
          [
            for (final (i, x) in urutan.indexed)
              if (x['jenis'] != 'singgah')
                Polyline(
                  points: _garis(x),
                  hitValue: i,
                  strokeWidth: x['jenis'] == 'kosong' ? 3 : 5,
                  color: _pilih == i ? C.utama : _warna(x),
                  pattern: x['jenis'] == 'kosong'
                      ? StrokePattern.dashed(segments: const [8, 10])
                      : x['moda'] == 'jalan'
                      ? const StrokePattern.dotted(spacingFactor: 1.7)
                      : const StrokePattern.solid(),
                ),
          ],
          MarkerLayer(
            markers: [
              for (final (i, x) in urutan.indexed)
                if (nomor[i] case (:final n, baru: true)) _tanda(urutan, i, x, n, terpilih == n),
            ],
          ),
        );
        daftar = _daftar(d, urutan, m);
      }
      return LayoutBuilder(
        builder: (_, k) {
          final melintang = k.maxWidth > k.maxHeight && k.maxWidth >= 600;
          return Flex(
            direction: melintang ? Axis.horizontal : Axis.vertical,
            children: [
              Expanded(flex: 12, child: peta),
              Expanded(flex: 13, child: daftar),
            ],
          );
        },
      );
    },
  );

  static List<LatLng> _semua(List<Peta> urutan) => [
    for (final x in urutan)
      if (x['jenis'] == 'singgah') _titik(x) else ..._garis(x),
  ];

  Marker _tanda(List<Peta> isi, int i, Peta x, int n, bool pilih) => Marker(
    point: _titik(x),
    width: 44,
    height: 44,
    child: Semantics(
      button: true,
      label: namaTempat(x),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _sorot(isi, i, dariPeta: true),
        child: Center(child: _Pin(n, bernama: x.ada('nama'), pilih: pilih)),
      ),
    ),
  );

  Widget _gambarPeta(List<Peta> isi, List<Polyline<int>> garis, Widget tanda) {
    return FlutterMap(
      mapController: _peta,
      options: MapOptions(
        // Seluruh Indonesia, sampai ada yang bisa dipaskan.
        initialCenter: const LatLng(-2.5, 118),
        initialZoom: 4,
        minZoom: 2,
        maxZoom: 19,
        backgroundColor: C.bg2,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () => setState(() {
          _siap = true;
          _dipas = null;
        }),
      ),
      children: [
        if (_ubin != null)
          TileLayer(
            urlTemplate: Ubin.alamat,
            tileProvider: _ubin,
            maxNativeZoom: 19,
            tileBuilder: C.gelapMode ? darkModeTileBuilder : null,
          ),
        GestureDetector(
          onTap: () {
            final x = _kena.value?.hitValues;
            if (x != null && x.isNotEmpty) _sorot(isi, x.first, dariPeta: true);
          },
          child: PolylineLayer<int>(
            hitNotifier: _kena,
            minimumHitbox: 18,
            polylines: garis,
          ),
        ),
        tanda,
        Align(
          alignment: Alignment.bottomRight,
          child: Container(
            color: C.paper.withValues(alpha: .8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(Ubin.kredit, style: kLabel.copyWith(fontSize: 10)),
          ),
        ),
      ],
    );
  }

  Widget _daftar(Peta d, List<Peta> urutan, MuatState m) {
    final nomor = nomoriTempat(urutan);
    final r = d.peta('ringkas') ?? {};
    final tempat = r.angka('tempat') ?? 0;
    final ringkas = [
      for (final x in r.daftar('moda'))
        '${jenisPerjalanan(x).$2} ${jarakTeks(x.angka('meter') ?? 0)}',
      if (tempat > 0) '$tempat tempat',
    ].join(' · ');
    return _panel(
      m,
      PilihTgl(d.teks('tgl'), (t) => setState(() => _tgl = t), maks: d.teks('hariIni')),
      // Bukan ListView: baris yang disorot dari peta harus bisa digulirkan
      // walau belum pernah terlihat.
      SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        if (ringkas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Text(ringkas, style: kRedup),
          ),
        if (urutan.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Kosong('Belum ada rekaman')),
        for (final (i, x) in urutan.indexed) _baris(d, urutan, i, x, nomor[i]?.n, m),
          ],
        ),
      ),
    );
  }

  Widget _panel(MuatState m, Widget kepala, Widget isi) => Container(
    decoration: BoxDecoration(
      color: C.paper,
      border: Border(top: BorderSide(color: C.border)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: PilihSatu(
            const [(false, 'Hari'), (true, 'Tempat')],
            _tempat,
            (t) => t == _tempat ? null : _ganti(t),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), child: kepala),
        Expanded(
          child: RefreshIndicator(
            color: C.utama,
            backgroundColor: C.paper,
            onRefresh: m.segar,
            child: isi,
          ),
        ),
      ],
    ),
  );

  /// Bisa ratusan tempat dan ribuan kunjungan, jadi yang dibangun hanya yang
  /// terlihat, termasuk baris-baris kunjungannya.
  Widget _daftarTempat(List<Peta> tempat, MuatState m) {
    final baris = <(int, Peta?)>[
      for (final (i, x) in tempat.indexed) ...[
        (i, null),
        if (_terbuka.contains('${x['id']}'))
          for (final k in x.daftar('kunjungan')) (i, k),
      ],
    ];
    return _panel(
      m,
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        child: Text('Tempat yang anda kunjungi', style: kBlockNama),
      ),
      ListView.builder(
        controller: _gulir,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 30),
        itemCount: max(1, baris.length),
        itemBuilder: (_, n) {
          if (baris.isEmpty) {
            return const Padding(padding: EdgeInsets.all(16), child: Kosong('Belum ada'));
          }
          final (i, k) = baris[n];
          return k == null ? _barisTempat(tempat, i, tempat[i], m) : _barisKunjungan(k);
        },
      ),
    );
  }

  Widget _barisTempat(List<Peta> tempat, int i, Peta x, MuatState m) {
    // Bukan letaknya: memberi nama menggeser titiknya sedikit.
    final kunci = '${x['id']}', buka = _terbuka.contains(kunci);
    return Container(
        key: _kunci[i],
        color: _pilih == i ? C.utama.withValues(alpha: .1) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        child: Row(
          children: [
            SizedBox(width: 28, child: Center(child: _Pin(i + 1, bernama: x.ada('nama')))),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _sorot(tempat, i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(namaTempat(x), style: kIsi),
                ),
              ),
            ),
            Semantics(
              button: true,
              expanded: buka,
              label: '${x['n']} kunjungan, lihat kapan',
              excludeSemantics: true,
              onTap: () => _bukaTutup(kunci),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => _bukaTutup(kunci),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
                  alignment: Alignment.center,
                  child: Text(
                    '(${x['n']})',
                    style: kIsi.copyWith(color: C.utama, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            IkonKecil(
              Icons.edit_outlined,
              x.ada('nama') ? 'Ganti nama' : 'Beri nama',
              () => namaiTempat(m, {...?x.daftar('kunjungan').firstOrNull, ...x}),
            ),
          ],
        ),
      );
  }

  Widget _barisKunjungan(Peta k) => InkWell(
    onTap: () => _ganti(false, tgl: k.teks('tgl')),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(56, 7, 16, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(kapanTeks(k), style: kIsi),
          Text(lamaTeks(k.angka('menit') ?? 0), style: kRedup),
        ],
      ),
    ),
  );

  void _bukaTutup(String kunci) =>
      setState(() => _terbuka.remove(kunci) ? null : _terbuka.add(kunci));

  Widget _baris(Peta d, List<Peta> urutan, int i, Peta x, int? n, MuatState m) {
    final singgah = n != null;
    final a = titik(x['jam']), z = titik(x['sampai']), lama = lamaTeks(x.angka('menit') ?? 0);
    final waktu = a == z ? a : '$a sampai $z';
    return Container(
      key: _kunci[i],
      color: _pilih == i ? C.utama.withValues(alpha: .1) : null,
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: singgah ? 9 : 6),
      child: Baris(
        singgah
            ? namaTempat(x)
            : '${jenisPerjalanan(x).$2} · ${jarakTeks(x.angka('meter') ?? 0)} · $lama',
        ket: singgah ? '$waktu · $lama' : waktu,
        kiri: SizedBox(
          width: 28,
          child: Center(
            child: singgah
                ? _Pin(n, bernama: x.ada('nama'))
                : Icon(jenisPerjalanan(x).$1, size: 20, color: _warna(x)),
          ),
        ),
        onTap: () => _sorot(urutan, i),
        bawah: [
          // Tempat di dalam tempat, misalnya toko di dalam pasar.
          for (final y in x.daftar('di'))
            InkWell(
              onTap: () => namaiTempat(m, {...y, 'tgl': d['tgl']}),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '${namaTempat(y)} · '
                  '${titik(y['jam'])} sampai ${titik(y['sampai'])}',
                  style: kRedup,
                ),
              ),
            ),
        ],
        kanan: singgah
            ? IkonKecil(
                Icons.edit_outlined,
                x.ada('nama') ? 'Ganti nama' : 'Beri nama',
                () => namaiTempat(m, {...x, 'tgl': d['tgl']}),
              )
            : null,
      ),
    );
  }

  static Color _warna(Peta x) => x['jenis'] == 'kosong'
      ? C.redup
      : x['moda'] == 'jalan'
      ? C.hijau
      : C.biru;
}

/// Pin semua tempat. Yang bertumpuk disembunyikan dulu, kecuali yang dipilih;
/// yang paling sering dikunjungi didahulukan.
class _PinTempat extends StatefulWidget {
  final List<LatLng> letak;
  final int? pilih;
  final Marker Function(int) tanda;
  const _PinTempat(this.letak, this.pilih, this.tanda);

  @override
  State<_PinTempat> createState() => _PinTempatState();
}

class _PinTempatState extends State<_PinTempat> {
  double? _zoom;
  List<Marker> _isi = const [];

  @override
  void didUpdateWidget(_PinTempat lama) {
    super.didUpdateWidget(lama);
    _zoom = null;
  }

  @override
  Widget build(BuildContext context) {
    // Dihitung ulang tiap seperempat tingkat, bukan tiap petanya digeser.
    final z = (MapCamera.of(context).zoom * 4).floorToDouble() / 4;
    if (z != _zoom) {
      _zoom = z;
      final p = widget.pilih;
      _isi = [
        for (final i in pinTerbaca(widget.letak, z))
          if (i != p) widget.tanda(i),
        if (p != null) widget.tanda(p),
      ];
    }
    return MarkerLayer(markers: _isi);
  }
}

/// Pin bernomor. Yang belum diberi nama pemiliknya berongga, juga yang
/// namanya baru diambil dari peta.
class _Pin extends StatelessWidget {
  final int n;
  final bool bernama, pilih;
  const _Pin(this.n, {required this.bernama, this.pilih = false});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Gerak.sedang,
    width: pilih ? 34 : 26,
    height: pilih ? 34 : 26,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: bernama ? C.utama : C.paper,
      border: Border.all(color: bernama ? C.paper : C.utama, width: 2),
      boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 4, offset: Offset(0, 1))],
    ),
    // Ukurannya tetap: nomornya harus muat di lingkaran pada huruf sebesar
    // apa pun.
    child: Text(
      '$n',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: bernama ? Colors.white : C.utama,
      ),
    ),
  );
}
