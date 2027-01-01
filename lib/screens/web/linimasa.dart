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

/// Linimasa: satu hari di peta dan sebagai daftar.
///
/// Hitungannya milik server (`GET linimasa`); layar ini hanya menggambar.

String jarakTeks(num m) =>
    m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km';

String lamaTeks(int m) => m < 60
    ? '$m mnt'
    : m % 60 == 0
    ? '${m ~/ 60} jam'
    : '${m ~/ 60} jam ${m % 60} mnt';

/// Satu nomor per tempat: pulang ke tempat yang sama tidak membuat pin kedua.
/// Null untuk yang bukan singgah.
List<({int n, bool baru})?> nomoriTempat(List<Peta> urutan) {
  final tempat = <LatLng>[];
  return [
    for (final x in urutan)
      if (x['jenis'] != 'singgah')
        null
      else
        () {
          final p = _titik(x);
          final k = tempat.indexWhere((t) => _dekat(t, p));
          if (k >= 0) return (n: k + 1, baru: false);
          tempat.add(p);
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

class LinimasaLayar extends StatefulWidget {
  final String? tgl;
  const LinimasaLayar({super.key, this.tgl});

  @override
  State<LinimasaLayar> createState() => _LinimasaLayarState();
}

class _LinimasaLayarState extends State<LinimasaLayar> {
  late String? _tgl = widget.tgl;
  final _peta = MapController();
  final _klien = RetryClient(Client());
  final _kena = ValueNotifier<LayerHitResult<int>?>(null);
  TileProvider? _ubin;
  bool _siap = false;

  /// Hari yang terakhir dipaskan ke peta. Penyegaran hari yang sama tidak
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

  void _sorot(List<Peta> urutan, int i, {bool dariPeta = false}) {
    setState(() => _pilih = i);
    if (dariPeta) {
      final c = _kunci[i].currentContext;
      if (c != null) {
        unawaited(Scrollable.ensureVisible(c, alignment: .3, duration: Gerak.sedang));
      }
      return;
    }
    final x = urutan[i];
    if (!_siap) return;
    if (x['jenis'] == 'singgah') {
      _peta.move(_titik(x), max(_peta.camera.zoom, 16));
    } else {
      _pas(_garis(x), tepi: 40);
    }
  }

  @override
  Widget build(BuildContext context) => Muat(
    jalur: _tgl == null ? 'linimasa' : 'linimasa?tgl=$_tgl',
    penuh: (c, d, m) {
      final urutan = d.daftar('urutan');
      if (_kunci.length != urutan.length) {
        _kunci = [for (final _ in urutan) GlobalKey()];
        _pilih = null;
      }
      if (_siap && _dipas != d.teks('tgl')) {
        _dipas = d.teks('tgl');
        _pilih = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _pas(_semua(urutan));
        });
      }
      return LayoutBuilder(
        builder: (_, k) {
          final melintang = k.maxWidth > k.maxHeight && k.maxWidth >= 600;
          return Flex(
            direction: melintang ? Axis.horizontal : Axis.vertical,
            children: [
              Expanded(flex: 12, child: _gambarPeta(urutan)),
              Expanded(flex: 13, child: _daftar(d, urutan, m)),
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

  Widget _gambarPeta(List<Peta> urutan) {
    final nomor = nomoriTempat(urutan);
    final terpilih = _pilih == null ? null : nomor[_pilih!]?.n;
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
            if (x != null && x.isNotEmpty) _sorot(urutan, x.first, dariPeta: true);
          },
          child: PolylineLayer<int>(
            hitNotifier: _kena,
            minimumHitbox: 18,
            polylines: [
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
          ),
        ),
        MarkerLayer(
          markers: [
            for (final (i, x) in urutan.indexed)
              if (nomor[i] case (:final n, baru: true))
                Marker(
                  point: _titik(x),
                  width: 44,
                  height: 44,
                  child: Semantics(
                    button: true,
                    label: x.ada('nama') ? x.teks('nama') : 'Tanpa nama',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _sorot(urutan, i, dariPeta: true),
                      child: Center(
                        child: _Pin(n, bernama: x.ada('nama'), pilih: terpilih == n),
                      ),
                    ),
                  ),
                ),
          ],
        ),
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
    final jalan = r.peta('jalan')?.angka('meter') ?? 0;
    final kendara = r.peta('kendaraan')?.angka('meter') ?? 0;
    final tempat = r.angka('tempat') ?? 0;
    final ringkas = [
      if (jalan > 0) 'Jalan kaki ${jarakTeks(jalan)}',
      if (kendara > 0) 'Berkendara ${jarakTeks(kendara)}',
      if (tempat > 0) '$tempat tempat',
    ].join(' · ');
    return Container(
      decoration: BoxDecoration(
        color: C.paper,
        border: Border(top: BorderSide(color: C.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: PilihTgl(
              d.teks('tgl'),
              (t) => setState(() => _tgl = t),
              maks: d.teks('hariIni'),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: C.utama,
              backgroundColor: C.paper,
              onRefresh: m.segar,
              // Bukan ListView: baris yang disorot dari peta harus bisa
              // digulirkan walau belum pernah terlihat.
              child: SingleChildScrollView(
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
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Kosong('Belum ada rekaman'),
                      ),
                    for (final (i, x) in urutan.indexed)
                      _baris(d, urutan, i, x, nomor[i]?.n, m),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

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
            ? (x.ada('nama') ? x.teks('nama') : 'Tanpa nama')
            : '${_nama(x)} · ${jarakTeks(x.angka('meter') ?? 0)} · $lama',
        ket: singgah ? '$waktu · $lama' : waktu,
        kiri: SizedBox(
          width: 28,
          child: Center(
            child: singgah
                ? _Pin(n, bernama: x.ada('nama'))
                : Icon(_ikon(x), size: 20, color: _warna(x)),
          ),
        ),
        onTap: () => _sorot(urutan, i),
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

  static String _nama(Peta x) => x['jenis'] == 'kosong'
      ? 'Tidak terekam'
      : x['moda'] == 'jalan'
      ? 'Jalan kaki'
      : 'Berkendara';

  static Color _warna(Peta x) => x['jenis'] == 'kosong'
      ? C.redup
      : x['moda'] == 'jalan'
      ? C.hijau
      : C.biru;

  static IconData _ikon(Peta x) => x['jenis'] == 'kosong'
      ? Icons.more_vert_rounded
      : x['moda'] == 'jalan'
      ? Icons.directions_walk_rounded
      : Icons.directions_car_filled_outlined;
}

/// Pin bernomor. Yang belum bernama berongga.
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
