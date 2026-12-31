import 'dart:math';

import 'package:flutter/material.dart';

import '../../server.dart';
import '../../theme.dart';
import 'hari.dart';
import 'rekaman.dart';
import 'tujuan.dart';
import 'umum.dart';

/// Kalender dua muka: Event menurut waktu terjadinya, Catatan menurut waktu
/// direkam. Kisinya sama, jadi berganti muka tidak menggeser apa pun.
///
/// Aturannya sama dengan `kalender.js` di web; bila berubah, ubah di keduanya.

int _menit(Object j) => int.parse('$j'.substring(0, 2)) * 60 + int.parse('$j'.substring(3, 5));
String _dariMenit(num n) =>
    '${'${n ~/ 60 % 24}'.padLeft(2, '0')}.${'${n.floor() % 60}'.padLeft(2, '0')}';

/// Yang waktunya bertabrakan dibagi berdampingan di kolom yang sama.
List<({int lajur, int dari})> berdampingan(List<({double a, double z})> butir) {
  final lajur = List.filled(butir.length, 0), dari = List.filled(butir.length, 1);
  final urut = [for (var i = 0; i < butir.length; i++) i]
    ..sort((p, q) {
      final x = butir[p].a.compareTo(butir[q].a);
      return x != 0 ? x : butir[q].z.compareTo(butir[p].z);
    });
  var kelompok = <int>[], ujung = <double>[];
  var akhir = -1.0;
  void tutup() {
    for (final i in kelompok) {
      dari[i] = ujung.length;
    }
    kelompok = [];
    ujung = [];
  }

  for (final i in urut) {
    final x = butir[i];
    if (x.a >= akhir) {
      tutup();
      akhir = -1;
    }
    var l = ujung.indexWhere((z) => z <= x.a);
    if (l < 0) {
      l = ujung.length;
      ujung.add(x.z);
    } else {
      ujung[l] = x.z;
    }
    lajur[i] = l;
    kelompok.add(i);
    akhir = max(akhir, x.z);
  }
  tutup();
  return [for (var i = 0; i < butir.length; i++) (lajur: lajur[i], dari: dari[i])];
}

/// Rekaman yang melewati tengah malam dipotong per hari. Detik sejak tengah
/// malam hari rekamannya; hasilnya menit.
List<({int hari, double a, double z})> perHari(num mulai, num? selesai) {
  final z = max(selesai ?? 0, mulai + 60);
  return [
    for (var h = (mulai / 86400).floor(); h * 86400 < z; h++)
      (hari: h, a: max(mulai - h * 86400, 0) / 60, z: min(z - h * 86400, 86400) / 60),
  ];
}

class _Butir {
  final String tgl, teks;
  final String? jam, samar;
  final double? a, z;
  final Color warna;
  final bool cek, selesai;
  final VoidCallback klik;
  final List<({double m, String isi})> poin;
  const _Butir({
    required this.tgl,
    required this.teks,
    required this.warna,
    required this.klik,
    this.jam,
    this.samar,
    this.a,
    this.z,
    this.cek = false,
    this.selesai = false,
    this.poin = const [],
  });
}

class KalenderLayar extends StatefulWidget {
  final String? tgl;
  final bool sehari;
  const KalenderLayar({super.key, this.tgl, this.sehari = false});

  @override
  State<KalenderLayar> createState() => _KalenderLayarState();
}

class _KalenderLayarState extends State<KalenderLayar> {
  late int _n = widget.sehari ? 1 : 7;
  late String _dari = _awal(widget.tgl ?? hariIniLokal());
  bool _event = Ingatan.baca('kalender') != 'catatan';
  final _gulir = ScrollController();
  bool _sudahGulir = false;

  String _awal(String t) => _n == 1 ? t : geserTgl(t, -urutHari(t));
  double get _tinggi => _n == 1 ? 96 : 46;

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  void _pindah(int arah) => setState(() => _dari = geserTgl(_dari, arah * _n));

  /// Jam yang sedang terlihat tetap sama walau skalanya berganti.
  void _ganti(int n, String tgl) {
    final jam = _gulir.hasClients ? _gulir.offset / _tinggi : 0.0;
    setState(() {
      _n = n;
      _dari = _awal(tgl);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_gulir.hasClients) {
        _gulir.jumpTo(min(jam * _tinggi, _gulir.position.maxScrollExtent));
      }
    });
  }

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'kalender?tgl=$_dari&hari=$_n',
    lagi: (d) => d.daftar('catatan').any(sedangBerjalan) ? const Duration(seconds: 8) : null,
    penuh: _gambar,
    tombol: (m) => FloatingActionButton(
      tooltip: 'Tambah',
      backgroundColor: C.utama,
      onPressed: () => _tambah(m),
      child: const Icon(Icons.add_rounded, color: Colors.white),
    ),
  );

  Future<void> _tambah(MuatState m) async {
    final kini = m.data?.teks('hariIni') ?? hariIniLokal(), t = _n == 1 ? _dari : kini;
    final x = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Kaca(
        radius: 20,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              for (final (k, i, n) in const [
                ('transkrip', Icons.note_add_outlined, 'Transkrip'),
                ('acara', Icons.event_outlined, 'Acara'),
                ('tugas', Icons.check_circle_outline_rounded, 'Tugas'),
                ('chat', Icons.chat_bubble_outline_rounded, 'Chat'),
              ])
                ListTile(
                  leading: Icon(i, size: 20, color: C.teks),
                  title: Text(n, style: kIsi),
                  onTap: () => Navigator.pop(ctx, k),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        ),
      ),
    );
    if (!mounted) return;
    switch (x) {
      case 'transkrip':
        await masukkanTranskrip(m, tgl: t.compareTo(kini) > 0 ? null : t);
      case 'acara':
        await ubahAcara(m, tgl: t);
      case 'tugas':
        await ubahTugas(m, tgl: t);
      case 'chat':
        await bukaTautan(context, 'chat');
        await m.segar();
    }
  }

  // ── satu butir diketuk ──────────────────────────────────────────────────

  Widget _kutipan(Peta x) => Kutip({
    'kutipan': x['kutipan'],
    'ucapan': x['ucapan'],
    'tgl': x['hariUcapan'],
  });

  /// Satu ketukan "Benar" cukup: kuning menjadi abu-abu.
  void _cek(MuatState m, Peta x, String jenis, VoidCallback ubah) => m.form(
    DialogIsian(
      judul: 'Perlu dicek',
      tombol: 'Benar',
      isi: (_) => [
        Text(x.teks('apa').isEmpty ? x.teks('judul') : x.teks('apa'), style: kBlockNama),
        Text(
          gabung([
            gabung([tglPendek(x.teks('tgl')), x.ada('jam') ? titik(x['jam']) : x.teks('samar')], ', '),
            x.teks('tempat'),
          ]),
          style: kRedup,
        ),
        if (x.ada('kutipan')) _kutipan(x),
      ],
      simpan: (_) => m.kirimForm('POST', '$jenis/${x['id']}/benar', const {}),
      lain: ('Ubah', ubah),
      hapus: () => m.tulis('DELETE', '$jenis/${x['id']}'),
    ),
  );

  void _ubahKejadian(MuatState m, Peta k) => m.form(
    DialogIsian(
      judul: 'Ubah kejadian',
      isi: (f) => [
        f.teks('apa', 'Kejadian', awal: k['apa'], maks: 240, baris: 4),
        f.tanggal('tgl', 'Tanggal', awal: k['tgl'], wajib: true),
        f.dua(
          f.jam('jam', 'Jam', awal: k['jam']),
          f.pilihan<String>('samar', 'Atau waktunya', [
            (null, '-'),
            for (final s in kSamar) (s, besarkan(s)),
          ], awal: k.ada('samar') ? k.teks('samar') : null),
        ),
        f.teks('tempat', 'Tempat', awal: k['tempat']),
        if (k.ada('kutipan')) _kutipan(k),
      ],
      simpan: (f) => m.kirimForm('POST', 'kejadian/${k['id']}', {
        'apa': f.nilai('apa'),
        'tgl': f.v['tgl'],
        'jam': f.v['jam'] ?? '',
        'samar': f.v['samar'] ?? '',
        'tempat': f.nilai('tempat'),
      }),
      hapus: () => m.pastikan('Hapus kejadian', k.teks('apa'), 'DELETE', 'kejadian/${k['id']}'),
    ),
  );

  void _bukaCatatan(MuatState m, Peta t) {
    if (t['status'] == 'suara') {
      namaiSuara(m, t['id']);
      return;
    }
    final mulai = t['mulai'] as num?, selesai = t['selesai'] as num?;
    m.form(
      DialogIsian(
        judul: t.teks('nama'),
        tombol: 'Transkrip',
        isi: (f) => [
          Text(
            gabung([
              tglPendek(t.teks('tgl')),
              mulai == null
                  ? null
                  : '${_dariMenit(mulai / 60)}'
                        '${selesai == null ? '' : ' sampai ${_dariMenit(selesai / 60)}'}',
              _status(t),
            ]),
            style: kRedup,
          ),
          for (final p in t.daftar('poin'))
            Baris(
              p.teks('isi'),
              kiri: Jam(p['detik'] == null ? '' : _dariMenit((p['detik'] as num) / 60)),
              onTap: () {
                f.tutup();
                bukaTautan(context, 'rekaman/${t['tgl']}/${p['ucapan']}');
              },
            ),
        ],
        simpan: (_) async => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) bukaTautan(context, 'rekaman/${t['tgl']}');
        }),
        lain: t['status'] == 'dibaca' ? null : ('Perbaiki', () => perbaikiRekaman(m, t['id'])),
        hapus: () => m.pastikan(
          'Hapus transkrip',
          '${t['nama']}, ${ribuan(t.angka('baris') ?? 0)} baris. Kejadian dan rencana yang '
              'belum dicek ikut terhapus, dan tidak bisa dikembalikan.',
          'DELETE',
          'rekaman/${t['id']}',
        ),
      ),
    );
  }

  static String _status(Peta t) =>
      t['status'] == 'selesai' || !t.ada('status') ? '' : statusRekaman(t);

  // ── isi tiap muka ───────────────────────────────────────────────────────

  Color _warna(Peta x, Color sendiri) => switch (x.angka('cek')) {
    1 => kKuning,
    0 => C.samar,
    _ => sendiri,
  };

  List<_Butir> _isiEvent(Peta d, MuatState m) {
    _Butir satu(Peta x, String? tgl, Object? jam, int lama, String teks, Color w, VoidCallback k) {
      final a = jam == null || jam == '' ? null : _menit(jam).toDouble();
      final s = a != null && x.ada('sampai') ? _menit(x['sampai']!).toDouble() : 0.0;
      return _Butir(
        tgl: tgl ?? '',
        jam: a == null ? null : '$jam',
        samar: x.ada('samar') ? x.teks('samar') : null,
        teks: teks,
        warna: w,
        cek: x.angka('cek') == 1,
        selesai: x.ada('selesai'),
        a: a,
        z: a == null ? null : min(s > a ? s : a + lama, 1440),
        klik: k,
      );
    }

    return [
      for (final x in d.daftar('acara'))
        satu(x, x['tgl'] as String?, x['jam'], 60, x.teks('judul'), _warna(x, C.biru), () {
          void ubah() => ubahAcara(m, a: x);
          x.angka('cek') == 1 ? _cek(m, x, 'acara', ubah) : ubah();
        }),
      for (final x in d.daftar('kejadian'))
        satu(x, x['tgl'] as String?, x['jam'], 40, x.teks('apa'), _warna(x, C.samar), () {
          void ubah() => _ubahKejadian(m, x);
          x.angka('cek') == 1 ? _cek(m, x, 'kejadian', ubah) : ubah();
        }),
      for (final x in d.daftar('tugas'))
        satu(
          x,
          (x['tgl'] ?? x['batas']) as String?,
          x['tgl'] == null ? null : x['jam'],
          x.angka('menit') ?? 30,
          x.teks('judul'),
          C.ungu,
          () => ubahTugas(m, t: x),
        ),
    ];
  }

  List<_Butir> _isiCatatan(Peta d, MuatState m) {
    final out = <_Butir>[];
    for (final j in d.daftar('jurnal')) {
      final a = j.ada('jam') ? _menit(j['jam']!).toDouble() : null;
      out.add(
        _Butir(
          tgl: j.teks('tgl'),
          jam: a == null ? null : j.teks('jam'),
          a: a,
          z: a == null ? null : min(a + 40, 1440),
          teks: j.teks('teks'),
          warna: C.hijau,
          klik: () => bukaTautan(context, 'jurnal/${j['tgl']}/${j['id']}').then((_) => m.segar()),
        ),
      );
    }
    for (final t in d.daftar('catatan')) {
      final poin = t.daftar('poin'), status = _status(t);
      final teks = status.isNotEmpty
          ? status
          : poin.isEmpty
          ? t.teks('nama')
          : '';
      final mulai = t['mulai'] as num?;
      if (mulai == null) {
        out.add(
          _Butir(
            tgl: t.teks('tgl'),
            teks: teks.isNotEmpty ? teks : poin.first.teks('isi'),
            warna: C.hijau,
            klik: () => _bukaCatatan(m, t),
          ),
        );
        continue;
      }
      for (final s in perHari(mulai, t['selesai'] as num? ?? mulai + 1800)) {
        out.add(
          _Butir(
            tgl: geserTgl(t.teks('tgl'), s.hari),
            jam: _dariMenit(s.a),
            a: s.a,
            z: s.z,
            teks: teks,
            warna: C.hijau,
            klik: () => _bukaCatatan(m, t),
            poin: [
              for (final p in poin)
                if (p['detik'] is num)
                  if ((p['detik'] as num) / 60 - s.hari * 1440 case final x
                      when x >= s.a && x <= s.z)
                    (m: x.toDouble(), isi: p.teks('isi')),
            ],
          ),
        );
      }
    }
    return out;
  }

  // ── gambar ──────────────────────────────────────────────────────────────

  static const _lebarJam = 28.0;

  Widget _gambar(BuildContext c, Peta d, MuatState m) {
    final dari = d.teks('dari'), kini = d.teks('hariIni');
    // Yang tampil bisa masih minggu sebelumnya selagi yang baru dimuat.
    final n = bacaTgl(d.teks('sampai')).difference(bacaTgl(dari)).inDays + 1;
    final hari = [for (var i = 0; i < n; i++) geserTgl(dari, i)];
    final semua = [
      for (final x in _event ? _isiEvent(d, m) : _isiCatatan(d, m))
        if (hari.contains(x.tgl)) x,
    ];
    final jamKini = d.ada('jam') ? _menit(d['jam']!) : 0;
    if (!_sudahGulir) {
      _sudahGulir = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_gulir.hasClients) return;
        final jam = hari.contains(kini) ? max(jamKini / 60 - 3, 0) : 5;
        _gulir.jumpTo(min(jam * _tinggi, _gulir.position.maxScrollExtent));
      });
    }
    final tengah = geserTgl(dari, n == 1 ? 0 : 3);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 10, 4),
          // Huruf besar: pilihan Event/Catatan turun ke baris kedua.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
              IkonKecil(Icons.chevron_left_rounded, 'Sebelumnya', () => _pindah(-1)),
              Flexible(
                child: Text(
                  n == 1
                      ? tglPendek(dari)
                      : '${kBulan[bacaTgl(tengah).month - 1]} ${tengah.substring(0, 4)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kBlockNama,
                ),
              ),
              IkonKecil(Icons.chevron_right_rounded, 'Berikutnya', () => _pindah(1)),
              if (!hari.contains(kini))
                IkonKecil(
                  Icons.today_rounded,
                  'Hari ini',
                  () => setState(() => _dari = _awal(kini)),
                ),
              ]),
              PilihSatu(const [(true, 'Event'), (false, 'Catatan')], _event, (v) {
                Ingatan.tulis('kalender', v ? 'event' : 'catatan');
                setState(() => _event = v);
              }),
            ],
          ),
        ),
        _kepala(hari, kini, semua),
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: (x) {
              final v = x.primaryVelocity ?? 0;
              if (v.abs() > 250) _pindah(v < 0 ? 1 : -1);
            },
            child: SingleChildScrollView(
              controller: _gulir,
              padding: const EdgeInsets.only(bottom: 90),
              child: SizedBox(
                height: _tinggi * 24,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: _lebarJam,
                      child: Stack(
                        children: [
                          for (var i = 1; i < 24; i++)
                            Positioned(
                              top: i * _tinggi - 7,
                              right: 5,
                              child: Text('$i'.padLeft(2, '0'), style: kLabel.copyWith(fontSize: 10)),
                            ),
                        ],
                      ),
                    ),
                    for (final t in hari)
                      Expanded(
                        child: _kolom(m, d, t, n, semua, t == kini ? jamKini : null),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _kepala(List<String> hari, String kini, List<_Butir> semua) => Container(
    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
    padding: const EdgeInsets.only(left: _lebarJam, bottom: 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 190),
      child: SingleChildScrollView(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final t in hari)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _ganti(hari.length == 1 ? 7 : 1, t),
                      child: Semantics(
                        button: true,
                        label: tglPendek(t),
                        child: Column(
                          children: [
                            Text(kHari[urutHari(t)].substring(0, 3), style: kLabel),
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: t == kini
                                  ? BoxDecoration(color: C.utama, shape: BoxShape.circle)
                                  : null,
                              child: Text(
                                '${int.parse(t.substring(8))}',
                                style: kIsi.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: t == kini ? Colors.white : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    for (final x in _seharian(semua, t))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(1, 2, 1, 0),
                        child: _kotak(
                          x,
                          Text(
                            '${x.samar == null ? '' : '${besarkan(x.samar!)} '}${x.teks}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _huruf(x, hari.length),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  static List<_Butir> _seharian(List<_Butir> s, String t) =>
      [
        for (final x in s)
          if (x.tgl == t && x.a == null) x,
      ]..sort(
        (p, q) => kSamar.indexOf(p.samar ?? '').compareTo(kSamar.indexOf(q.samar ?? '')),
      );

  TextStyle _huruf(_Butir x, int n) => TextStyle(
    fontSize: n == 1 ? uk(12.5) : 9.5,
    height: 1.2,
    color: C.teks,
    fontFamily: kIsi.fontFamily,
    decoration: x.selesai ? TextDecoration.lineThrough : null,
  );

  Widget _kotak(_Butir x, Widget isi) => Semantics(
    button: true,
    label: gabung([
      x.jam == null ? (x.samar == null ? null : besarkan(x.samar!)) : titik(x.jam),
      x.teks.isNotEmpty ? x.teks : x.poin.firstOrNull?.isi ?? 'Catatan',
      x.cek ? 'perlu dicek' : null,
    ], ', '),
    excludeSemantics: true,
    child: GestureDetector(
      onTap: x.klik,
      child: Container(
        clipBehavior: Clip.hardEdge,
        padding: const EdgeInsets.fromLTRB(4, 2, 2, 1),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            x.warna.withValues(alpha: x.selesai ? 0.08 : 0.2),
            C.paper,
          ),
          borderRadius: BorderRadius.circular(5),
          border: Border(left: BorderSide(color: x.warna, width: 2.5)),
        ),
        child: isi,
      ),
    ),
  );

  Widget _kolom(MuatState m, Peta d, String t, int n, List<_Butir> semua, int? garis) {
    final px = _tinggi / 60, paling = 20 / px;
    final isi = [
      for (final x in semua)
        if (x.tgl == t && x.a != null) x,
    ];
    final letak = [
      for (final x in isi)
        () {
          final a = min(x.a!, 1440 - paling);
          return (a: a, z: max(x.z!, a + paling));
        }(),
    ];
    final lajur = berdampingan(letak);
    final singgah = _event
        ? [
            for (final x in d.daftar('singgah'))
              if (x['tgl'] == t) x,
          ]
        : const <Peta>[];
    final kiri = singgah.isEmpty
        ? 0.0
        : n == 1
        ? 66.0
        : 5.0;
    return Container(
      decoration: BoxDecoration(border: Border(left: BorderSide(color: C.border, width: 0.6))),
      child: LayoutBuilder(
        builder: (_, k) {
          final lebar = k.maxWidth - kiri;
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: !_event
                      ? null
                      : (x) {
                          final j = min(x.localPosition.dy ~/ _tinggi, 23);
                          ubahAcara(m, tgl: t, jam: '${'$j'.padLeft(2, '0')}:00');
                        },
                  child: CustomPaint(painter: _Garis(_tinggi, C.border)),
                ),
              ),
              for (final x in singgah) _singgah(m, x, n, px, kiri),
              for (final (i, x) in isi.indexed)
                Positioned(
                  top: letak[i].a * px,
                  height: (letak[i].z - letak[i].a) * px - 1,
                  left: kiri + lebar * lajur[i].lajur / lajur[i].dari,
                  width: max(lebar / lajur[i].dari - 1, 4),
                  child: _kotak(x, _isiButir(x, n, px)),
                ),
              if (garis != null)
                Positioned(
                  top: garis * px,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(child: Container(height: 1.6, color: C.merah)),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Poin diletakkan di jamnya. Yang terlalu rapat dilewati di sini; semuanya
  /// tetap ada saat kotaknya diketuk.
  Widget _isiButir(_Butir x, int n, double px) {
    final jam = n == 1 || x.poin.isNotEmpty ? '${titik(x.jam)} ' : '';
    final tinggi = (x.z! - x.a!) * px, sela = n == 1 ? 20.0 : 27.0;
    final gaya = _huruf(x, n);
    final muat = <(double, String)>[];
    var akhir = 14 - sela;
    for (final p in x.poin) {
      final y = max((p.m - x.a!) * px, muat.isEmpty ? 14.0 : 0.0);
      if (y - akhir >= sela && y + 12 <= tinggi) {
        muat.add((y, p.isi));
        akhir = y;
      }
    }
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: muat.isEmpty ? 0 : null,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: jam, style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: x.teks),
              ],
            ),
            style: gaya,
            maxLines: muat.isEmpty ? max((tinggi - 3) ~/ (gaya.fontSize! * 1.2), 1) : 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        for (final (i, (y, isi)) in muat.indexed)
          Positioned(
            top: y,
            left: 0,
            right: 0,
            height: max((i + 1 < muat.length ? muat[i + 1].$1 : tinggi) - y - 1, 12),
            child: Text(isi, style: gaya, overflow: TextOverflow.fade),
          ),
      ],
    );
  }

  /// Di mana kamu saat itu: garis tipis di seminggu, lajur bernama di sehari.
  Widget _singgah(MuatState m, Peta x, int n, double px, double lebar) {
    final a = _menit(x['jam']!), s = x.teks('sampai');
    final z = s == '24:00' ? 1440 : _menit(s);
    final w = x.ada('nama') ? C.oranye : C.samar;
    return Positioned(
      top: a * px,
      left: 0,
      width: lebar - 1,
      height: max((z - a) * px - 1, 3),
      child: GestureDetector(
        onTap: n == 1 ? () => namaiTempat(m, x) : null,
        child: Container(
          clipBehavior: Clip.hardEdge,
          padding: n == 1 ? const EdgeInsets.all(3) : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: w.withValues(alpha: n == 1 ? 0.18 : 0.7),
            borderRadius: BorderRadius.circular(n == 1 ? 5 : 2),
          ),
          child: n == 1
              ? Text(
                  '${x.ada('nama') ? x['nama'] : '?'}\n${titik(x['jam'])}',
                  overflow: TextOverflow.fade,
                  style: TextStyle(fontSize: 10.5, height: 1.2, color: C.teks),
                )
              : null,
        ),
      ),
    );
  }
}

class _Garis extends CustomPainter {
  final double tinggi;
  final Color warna;
  const _Garis(this.tinggi, this.warna);

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = warna
      ..strokeWidth = 0.6;
    for (var i = 1; i < 24; i++) {
      c.drawLine(Offset(0, i * tinggi), Offset(s.width, i * tinggi), p);
    }
  }

  @override
  bool shouldRepaint(_Garis l) => l.tinggi != tinggi || l.warna != warna;
}
