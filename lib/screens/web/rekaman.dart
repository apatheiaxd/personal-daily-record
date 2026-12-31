import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kunci.dart';
import '../../server.dart';
import '../../theme.dart';
import '../../urai.dart';
import 'jurnal.dart';
import 'tujuan.dart';
import 'umum.dart';

const kSebab = {
  'rem': 'Ditahan dari konsol',
  'tanpa-kunci': 'Kunci AI belum dipasang',
  'kunci': 'Kunci AI ditolak',
  'jatah': 'Jatah AI hari ini habis',
};

bool diAntrean(Peta t) => const ['suara', 'tunggu', 'antre', 'dibaca'].contains(t['status']);
bool sedangBerjalan(Peta t) => t['status'] == 'antre' || t['status'] == 'dibaca';
int _persen(Peta t) =>
    t.ada('bagian') ? ((t['terbaca'] as num? ?? 0) / (t['bagian'] as num) * 100).round() : 0;

/// Keterangan rekaman yang belum jadi, dipakai juga di kalender.
String statusRekaman(Peta t) => switch (t['status']) {
  'suara' => 'Siapa yang bicara?',
  'tunggu' => 'Menunggu kamu',
  'disimpan' => 'Belum dibaca AI',
  _ when t.ada('sebab') => '${kSebab[t['sebab']] ?? 'AI sedang tidak menjawab'}, dicoba lagi sendiri',
  'dibaca' => 'Dibaca ${_persen(t)}%',
  _ => 'Menunggu giliran AI',
};

class BarisAntre extends StatelessWidget {
  final MuatState m;
  final Peta t;
  const BarisAntre(this.m, this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = t.teks('status'), id = t['id'], baris = ribuan(t.angka('baris') ?? 0);
    return Baris(
      t.teks('nama'),
      ket: gabung([tglPendek(t.teks('tgl')), '$baris baris', statusRekaman(t)]),
      bawah: [
        const SizedBox(height: 8),
        if (s == 'dibaca')
          Bilah(_persen(t) / 100, warna: C.utama)
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (s == 'suara') TombolTeks('Beri nama', () => namaiSuara(m, id), isi: true),
              if (s == 'disimpan' || s == 'tunggu')
                TombolTeks('Olah', () => m.tulis('POST', 'rekaman/$id/olah'), isi: true),
              TombolTeks('Perbaiki', () => perbaikiRekaman(m, id)),
              if (s != 'disimpan')
                TombolTeks(
                  'Simpan saja',
                  () => m.tulis('POST', 'rekaman/$id/simpan'),
                  warna: C.redup,
                ),
            ],
          ),
      ],
      kanan: s == 'dibaca'
          ? null
          : IkonKecil(
              Icons.delete_outline_rounded,
              'Hapus ${t['nama']}',
              () => m.pastikan(
                'Hapus rekaman',
                '${t['nama']}, $baris baris, tidak bisa dikembalikan.',
                'DELETE',
                'rekaman/$id',
              ),
            ),
    );
  }
}

Future<void> perbaikiRekaman(MuatState m, Object? id) async {
  try {
    final d = await Server.kirim('GET', 'rekaman/$id/teks');
    await m.form(
      DialogIsian(
        judul: 'Perbaiki',
        isi: (f) => [f.teks('teks', '', awal: d['teks'], maks: 8000000, baris: 14)],
        simpan: (f) => m.kirimForm('POST', 'rekaman/$id/teks', {'teks': f.kolom('teks').text}),
      ),
    );
  } on GalatServer catch (e) {
    if (m.mounted) kabarkan(m.context, e.pesan);
  }
}

Future<void> namaiSuara(MuatState m, Object? id) async {
  try {
    final suara = (await Server.kirim('GET', 'rekaman/$id/suara')).daftar('suara');
    await m.form(
      DialogIsian(
        judul: 'Siapa yang bicara?',
        isi: (f) => [
          for (final (i, s) in suara.indexed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                f.teks(
                  s.teks('label'),
                  'Suara ${i + 1} · ${s['baris']} baris',
                  maks: 40,
                  contoh: 'Aku, nama orang, atau kosongkan',
                ),
                for (final c in (s['contoh'] as List?) ?? const [])
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('"$c"', style: kRedup.copyWith(fontStyle: FontStyle.italic)),
                  ),
              ],
            ),
        ],
        simpan: (f) => m.kirimForm('POST', 'rekaman/$id/suara', {
          'nama': {for (final s in suara) s.teks('label'): f.nilai(s.teks('label'))},
        }),
      ),
    );
  } on GalatServer catch (e) {
    if (m.mounted) kabarkan(m.context, e.pesan);
  }
}

/// Satu pintu untuk berkas dan teks tempelan. Jam mulai hanya ditanya bila
/// transkripnya tidak memuat jam.
Future<void> masukkanTranskrip(MuatState m, {String? tgl}) async {
  const ch = MethodChannel('workspace/native');
  String nama = '';
  String? berkas;
  HasilUrai? hasil;
  Peta? jawab;

  void hitung(DialogIsianState f) {
    final isi = berkas ?? f.kolom('teks').text;
    hasil = isi.trim().isEmpty
        ? null
        : urai(
            isi,
            nama: nama.isEmpty ? 'tempel.txt' : nama,
            mulai: (f.v['mulai'] as String?) ?? '00:00',
          );
  }

  String jam(int x) =>
      '${'${x ~/ 3600 % 24}'.padLeft(2, '0')}.${'${x ~/ 60 % 60}'.padLeft(2, '0')}';

  String ringkas(DialogIsianState f) {
    final r = hasil;
    if (r == null) return '';
    if (r.baris.isEmpty) return 'Tidak ada tulisan yang terbaca';
    final d = [for (final x in r.baris) ?x.detik];
    final berjam = d.isNotEmpty && (r.cara == 'jam' || f.v['mulai'] != null);
    return '${ribuan(r.baris.length)} baris'
        '${berjam ? ', ${jam(d.first)} sampai ${jam(r.akhir ?? d.last)}' : ''}';
  }

  final jadi = await m.form(
    DialogIsian(
      judul: 'Masukkan transkrip',
      tombol: 'Masukkan',
      isi: (f) => [
        Tombol(
          berkas == null ? 'Pilih berkas' : nama,
          ikon: Icons.description_outlined,
          onTap: () async {
            try {
              final j = await Kunci.lewatDialogSistem(
                () => ch.invokeMethod<Map<Object?, Object?>>('pilihTranskrip'),
              );
              if (j == null || !f.mounted) return;
              f.ubah(() {
                nama = '${j['nama'] ?? ''}';
                berkas = '${j['isi'] ?? ''}';
                final n = dariNama(nama);
                if (n.tgl != null && n.tgl!.compareTo(hariIniLokal()) <= 0) f.v['tgl'] = n.tgl;
                if (n.mulai != null) f.v['mulai'] = n.mulai;
                hitung(f);
              });
            } on PlatformException catch (e) {
              if (m.mounted) kabarkan(m.context, e.message ?? 'Berkasnya tidak terbaca.');
            }
          },
        ),
        if (berkas == null)
          f.teks(
            'teks',
            'Atau tempel teksnya',
            maks: 8000000,
            baris: 8,
            contoh: '[13:09] kemarin sore ada kebakaran',
            onUbah: (_) => f.ubah(() => hitung(f)),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TombolTeks(
              'Batalkan berkas',
              () => f.ubah(() {
                berkas = null;
                nama = '';
                hitung(f);
              }),
              warna: C.redup,
            ),
          ),
        if (hasil != null && hasil!.cara != 'jam')
          f.dua(
            f.tanggal('tgl', 'Tanggal', awal: tgl ?? hariIniLokal(), wajib: true, maks: hariIniLokal()),
            f.jam('mulai', 'Mulai jam', onUbah: () => f.ubah(() => hitung(f))),
          )
        else
          f.tanggal('tgl', 'Tanggal', awal: tgl ?? hariIniLokal(), wajib: true, maks: hariIniLokal()),
        if (hasil != null) Text(ringkas(f), style: kRedup),
      ],
      simpan: (f) async {
        hitung(f);
        final r = hasil, mulai = f.v['mulai'] as String?;
        if (r == null || r.baris.isEmpty) {
          throw const GalatServer('Tidak ada tulisan yang terbaca.', 422);
        }
        if (r.cara == 'rekaman' && mulai == null) {
          throw const GalatServer('Isi dulu jam mulainya.', 422);
        }
        jawab = await m.kirimForm('POST', 'rekaman', {
          'tgl': f.v['tgl'],
          'nama': nama.isEmpty ? 'Transkrip' : nama,
          'mulai': r.cara != 'jam' && mulai != null
              ? int.parse(mulai.substring(0, 2)) * 3600 + int.parse(mulai.substring(3, 5)) * 60
              : null,
          'selesai': r.akhir,
          'baris': [
            for (final x in r.baris) [x.detik, x.siapa, x.teks],
          ],
        });
      },
    ),
  );
  final j = jawab;
  if (!jadi || j == null || !m.mounted) return;
  if (j.ya('sudahAda')) {
    kabarkan(m.context, 'Transkrip ini sudah pernah masuk');
  } else if (j.ada('suara')) {
    await namaiSuara(m, j['id']);
  } else {
    kabarkan(m.context, 'Masuk, sedang dibaca AI');
  }
}

// ── Rekaman ───────────────────────────────────────────────────────────────

class RekamanLayar extends StatelessWidget {
  const RekamanLayar({super.key});

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'rekaman',
    lagi: (d) => d.daftar('hari').any((x) => x.daftar('transkrip').any(sedangBerjalan))
        ? const Duration(seconds: 8)
        : null,
    isi: (c, d, m) {
      final hari = d.daftar('hari');
      final antre = [for (final x in hari) ...x.daftar('transkrip').where(diAntrean)];
      final jadi = [
        for (final x in hari)
          if (x.ada('kejadian') || x.daftar('transkrip').any((t) => !diAntrean(t))) x,
      ];
      return [
        const KolomCari(key: ValueKey('cari')),
        Tombol(
          'Masukkan transkrip',
          ikon: Icons.note_add_outlined,
          utama: true,
          onTap: () => masukkanTranskrip(m),
        ),
        const SizedBox(height: 22),
        Kotak('Antrean', jumlah: antre.length, [
          if (antre.isEmpty) const Kosong('Kosong'),
          for (final t in antre) BarisAntre(m, t),
        ]),
        Kotak('Tersimpan', jumlah: jadi.length, [
          if (jadi.isEmpty) const Kosong('Belum ada'),
          for (final x in jadi) _hari(c, m, x),
        ]),
      ];
    },
  );

  Widget _hari(BuildContext c, MuatState m, Peta x) {
    final s = x.daftar('transkrip').where((t) => !diAntrean(t)).toList();
    final mentah = s.where((t) => t['status'] == 'disimpan').length;
    return Baris(
      tglPendek(x.teks('tgl')),
      ket: gabung([
        '${x['kejadian'] ?? 0} kejadian',
        '${ribuan(s.fold(0, (a, t) => a + (t.angka('baris') ?? 0)))} baris',
        mentah > 0 ? '$mentah belum dibaca AI' : null,
      ]),
      kanan: Icon(Icons.chevron_right_rounded, color: C.samar),
      onTap: () => HalamanWeb.buka(
        c,
        'Rekaman',
        RekamanHariLayar(x.teks('tgl')),
      ).then((_) => m.segar()),
    );
  }
}

/// Satu hari: kejadiannya, jurnalnya, dan seluruh transkripnya. Transkrip bisa
/// ribuan baris, jadi hanya yang terlihat yang digambar.
class RekamanHariLayar extends StatefulWidget {
  final String tgl;

  /// Ucapan yang dituju tautan.
  final int? tuju;
  const RekamanHariLayar(this.tgl, {super.key, this.tuju});

  @override
  State<RekamanHariLayar> createState() => _RekamanHariLayarState();
}

class _RekamanHariLayarState extends State<RekamanHariLayar> {
  late String _tgl = widget.tgl;
  final _pusat = GlobalKey();
  bool _dialihkan = false;

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'rekaman/hari?tgl=$_tgl',
    lagi: (d) => widget.tuju == null && d.daftar('transkrip').any(sedangBerjalan)
        ? const Duration(seconds: 8)
        : null,
    penuh: _penuh,
  );

  Widget _penuh(BuildContext c, Peta d, MuatState m) {
    // Ucapan yang sebenarnya dari jurnal dibuka di jurnalnya.
    final asal = widget.tuju == null
        ? null
        : d.daftar('dariJurnal').where((x) => x.angka('id') == widget.tuju).firstOrNull;
    if (asal != null && !_dialihkan) {
      _dialihkan = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pop(context);
          bukaTautan(context, 'jurnal/${d['tgl']}/${asal['jurnal']}');
        }
      });
    }
    final u = (d['ucapan'] as List?) ?? const [];
    final i = widget.tuju == null
        ? -1
        : u.indexWhere((x) => x is Map && x['id'] == widget.tuju);
    const tepi = EdgeInsets.symmetric(horizontal: 18);
    final kepala = SliverPadding(
      padding: tepi.copyWith(top: 12),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _kepala(c, d, m, u.length),
        ),
      ),
    );
    Widget daftar(int dari, int n, int arah, [Key? k]) => SliverPadding(
      key: k,
      padding: tepi,
      sliver: SliverList.builder(
        itemCount: n,
        itemBuilder: (_, x) => _ucapan(Peta.from(u[dari + x * arah] as Map)),
      ),
    );
    return RefreshIndicator(
      color: C.utama,
      onRefresh: m.segar,
      child: CustomScrollView(
        key: ValueKey('$_tgl-$i'),
        physics: const AlwaysScrollableScrollPhysics(),
        center: i > 0 ? _pusat : null,
        anchor: i > 0 ? 0.3 : 0,
        slivers: [
          kepala,
          if (i > 0) ...[
            daftar(i - 1, i, -1),
            daftar(i, u.length - i, 1, _pusat),
          ] else
            daftar(0, u.length, 1),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _ucapan(Peta x) => Container(
    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
    decoration: x.angka('id') == widget.tuju
        ? BoxDecoration(
            color: C.utama.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          )
        : null,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Jam(titik(x['jam'])),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: kIsi,
              children: [
                if (x.ada('siapa'))
                  TextSpan(
                    text: '${x['siapa']}  ',
                    style: TextStyle(color: C.redup, fontWeight: FontWeight.w600),
                  ),
                TextSpan(text: x.teks('teks')),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _kepala(BuildContext c, Peta d, MuatState m, int n) {
    final transkrip = d.daftar('transkrip'), kejadian = d.daftar('kejadian');
    final jurnal = d.daftar('jurnal'), tgl = d.teks('tgl');
    return [
      PilihTgl(tgl, (t) => setState(() => _tgl = t), maks: hariIniLokal()),
      const SizedBox(height: 10),
      Tombol(
        'Masukkan transkrip',
        ikon: Icons.note_add_outlined,
        onTap: () => masukkanTranskrip(m, tgl: tgl),
      ),
      const SizedBox(height: 22),
      if (transkrip.any((t) => t['status'] != 'selesai'))
        Kotak('Belum selesai', [
          for (final t in transkrip)
            if (t['status'] != 'selesai') BarisAntre(m, t),
        ]),
      Kotak('Kejadian', jumlah: kejadian.length, [
        if (kejadian.isEmpty) const Kosong('Kosong'),
        for (final k in kejadian)
          Baris(
            k.teks('apa'),
            kiri: Jam(k.ada('jam') ? titik(k['jam']) : k.teks('samar')),
            ket: gabung([k.teks('tempat'), k.angka('cek') == 1 ? 'perlu dicek' : null]),
            onTap: k.ada('ucapan')
                ? () => bukaTautan(c, 'rekaman/${k['hariUcapan'] ?? tgl}/${k['ucapan']}')
                : null,
            kanan: IkonKecil(
              Icons.delete_outline_rounded,
              'Hapus kejadian',
              () => m.pastikan('Hapus kejadian', k.teks('apa'), 'DELETE', 'kejadian/${k['id']}'),
            ),
          ),
      ]),
      if (jurnal.isNotEmpty)
        Kotak('Jurnal', jumlah: jurnal.length, [for (final j in jurnal) SatuTulisan(m, j)]),
      if (transkrip.isNotEmpty) ...[
        Seksi('Transkrip  ${ribuan(n)}'),
        for (final t in transkrip)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Baris(
              t.teks('nama'),
              ket: '${ribuan(t.angka('baris') ?? 0)} baris',
              kanan: Row(
                children: [
                  if (t['status'] == 'selesai')
                    IkonKecil(
                      Icons.edit_outlined,
                      'Perbaiki ${t['nama']}',
                      () => perbaikiRekaman(m, t['id']),
                    ),
                  IkonKecil(
                    Icons.delete_outline_rounded,
                    'Hapus ${t['nama']}',
                    () => m.pastikan(
                      'Hapus transkrip',
                      '${t['nama']}, ${ribuan(t.angka('baris') ?? 0)} baris. Kejadian dari '
                          'transkrip ini ikut terhapus dan tidak bisa dikembalikan.',
                      'DELETE',
                      'rekaman/${t['id']}',
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
      ],
    ];
  }
}
