import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../server.dart';
import '../../sinkron.dart';
import '../../theme.dart';
import '../../timeline.dart';
import '../../ubin.dart';
import 'umum.dart';

/// Halaman yang bisa dibuka pertama kali, urutannya sama dengan menu.
const kHalaman = [
  ('catatan', 'Catatan', Icons.sticky_note_2_outlined),
  ('kalender', 'Kalender', Icons.calendar_month_outlined),
  ('hari', 'Hari ini', Icons.wb_sunny_outlined),
  ('linimasa', 'Linimasa', Icons.route_outlined),
  ('evaluasi', 'Evaluasi', Icons.fact_check_outlined),
  ('ringkasan', 'Ringkasan', Icons.insights_rounded),
  ('jurnal', 'Jurnal', Icons.menu_book_outlined),
  ('kebiasaan', 'Kebiasaan', Icons.repeat_rounded),
  ('tugas', 'Tugas', Icons.check_circle_outline_rounded),
  ('rekaman', 'Rekaman', Icons.graphic_eq_rounded),
  ('chat', 'Chat', Icons.chat_bubble_outline_rounded),
];

String _kapan(DateTime d) =>
    '${tglPendek(hariLokal(d.millisecondsSinceEpoch))} '
    '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// Pengaturan yang tersimpan di web, ditambah keadaan sinkron HP ini.
class SetelanWebLayar extends StatefulWidget {
  const SetelanWebLayar({super.key});

  @override
  State<SetelanWebLayar> createState() => _SetelanWebLayarState();
}

class _SetelanWebLayarState extends State<SetelanWebLayar> {
  Future<void> _simpan(Peta o) async {
    try {
      final j = await Server.tulis('POST', 'setelan', o);
      if (mounted) {
        kabarkan(context, j == null ? 'Disimpan di HP. Dikirim saat tersambung.' : 'Tersimpan');
      }
    } on GalatServer catch (e) {
      if (mounted) kabarkan(context, e.pesan);
    }
  }

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'setelan',
    isi: (c, d, m) {
      final tema = d.peta('tema') ?? {};
      // Peta yang sama dipakai semua kolom: menyimpan satu hari tidak boleh
      // mengembalikan perubahan hari lain.
      void taruh(int x, Peta o) {
        final t = {'nama': '', 'tanya': <Object?>[], 'minggu': false, ...?tema.peta('$x'), ...o};
        tema['$x'] = t;
        d['tema'] = tema;
        if (mounted) setState(() {});
        _simpan({'tema': tema});
      }

      final sesi = d.daftar('sesi');
      return [
        const KartuSinkron(),
        Kotak('Halaman pertama', [
          DropdownButtonFormField<String>(
            initialValue: Ingatan.baca('halaman') ?? 'catatan',
            isExpanded: true,
            style: kIsi,
            dropdownColor: C.paper,
            decoration: hiasIsian('Yang dibuka pertama kali'),
            items: [
              for (final (k, n, _) in kHalaman)
                DropdownMenuItem(value: k, child: Text(n, style: kIsi)),
            ],
            onChanged: (k) => Ingatan.tulis('halaman', k),
          ),
        ]),
        Kotak('Tema hari', [
          for (final x in const [1, 2, 3, 4, 5, 6, 0])
            if (tema.peta('$x') ?? {} case final Peta t)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IsianDiam(
                    kHari[x],
                    t.teks('nama'),
                    (v) => taruh(x, {'nama': v}),
                    maks: 60,
                    key: ValueKey('tema-$x'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Centang(
                        t.ya('minggu'),
                        'Tinjau tujuh hari',
                        () => taruh(x, {'minggu': !t.ya('minggu')}),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text('Tinjau tujuh hari', style: kRedup)),
                    ],
                  ),
                  if (t.ada('nama') || ((t['tanya'] as List?)?.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 10),
                    IsianDiam(
                      'Pertanyaan evaluasi, satu per baris',
                      ((t['tanya'] as List?) ?? const []).join('\n'),
                      (v) => taruh(x, {'tanya': v.split('\n')}),
                      key: ValueKey('tanya-$x'),
                    ),
                  ],
                ],
              ),
        ]),
        Kotak('Visi hidup', [
          IsianDiam('', d.teks('visi'), (v) => _simpan({'visi': v}), key: const ValueKey('visi')),
        ]),
        Kotak('Jam ${d.teks('zona')}'.trim(), [
          for (final (k, n) in const [('bangun', 'Bangun'), ('tidur', 'Tidur')])
            Baris(
              n,
              kanan: TombolTeks(
                d.ada(k) ? titik(d[k]) : 'Atur',
                () => _jam(m, k, n, d[k] as String?),
              ),
            ),
        ]),
        if (d.peta('lokasi') case final l?) _lokasi(m, l),
        _claude(m, d.peta('claude')),
        Kotak('Perangkat', jumlah: sesi.length, [
          for (final s in sesi)
            Baris(
              '${s.ada('nama') ? s['nama'] : 'Perangkat'}${s.ya('ini') ? ' · ini' : ''}',
              ket: s['terakhir'] is num
                  ? 'terakhir ${tglPendek(hariLokal(s.angka('terakhir')!))}'
                  : null,
              kanan: s.ya('ini')
                  ? TombolTeks('Keluar', _keluar, warna: C.merah)
                  : TombolTeks('Keluarkan', () => m.tulis('DELETE', 'sesi/${s['id']}')),
            ),
        ]),
      ];
    },
  );

  Future<void> _jam(MuatState m, String k, String n, String? awal) => m.form(
    DialogIsian(
      judul: n,
      isi: (f) => [f.jam(k, 'Jam', awal: awal)],
      simpan: (f) => m.kirimForm('POST', 'setelan', {k: f.v[k] ?? ''}),
    ),
  );

  Future<void> _keluar() async {
    final n = Server.jumlahAntre;
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Keluar dari web?', style: kSub),
        content: Text(
          'Blok dan berkas di HP tetap ada, tapi berhenti disamakan dengan web'
          '${n > 0 ? '. $n perubahan yang belum terkirim akan hilang' : ''}.',
          style: kRedup,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Keluar', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya == true) await Server.keluar();
  }

  Widget _lokasi(MuatState m, Peta l) {
    Widget pilih(String nama, String k, List<(int, String)> daftar) => DropdownButtonFormField<int>(
      initialValue: daftar.any((x) => x.$1 == l.angka(k)) ? l.angka(k) : null,
      isExpanded: true,
      style: kIsi,
      dropdownColor: C.paper,
      decoration: hiasIsian(nama),
      items: [
        for (final (n, t) in daftar) DropdownMenuItem(value: n, child: Text(t, style: kIsi)),
      ],
      onChanged: (n) => m.tulis('POST', 'lokasi/setelan', badan: {k: n}),
    );
    final jeda = l.ya('jeda');
    return Kotak(
      'Lokasi',
      aksi: TombolTeks(
        jeda ? 'Lanjutkan' : 'Jeda',
        () => m.tulis('POST', 'lokasi/setelan', badan: {'jeda': !jeda}),
        isi: jeda,
      ),
      [
        pilih('Rekam saat bergerak', 'selang', const [
          (1, 'tiap 1 menit'),
          (2, 'tiap 2 menit'),
          (5, 'tiap 5 menit'),
          (15, 'tiap 15 menit'),
        ]),
        pilih('Simpan titik mentah', 'simpan', const [
          (30, '30 hari'),
          (90, '90 hari'),
          (365, '1 tahun'),
          (0, 'selamanya'),
        ]),
        // Server lama belum mengenal setelan ini.
        if (l.ada('singgah'))
          pilih('Dihitung singgah sesudah diam', 'singgah', const [
            (5, '5 menit'),
            (10, '10 menit'),
            (15, '15 menit'),
            (30, '30 menit'),
          ]),
        for (final p in l.daftar('perangkat'))
          Baris(
            p.teks('nama'),
            ket: p['terakhir'] is num && p['terakhir'] != 0
                ? 'kirim terakhir ${tglPendek(hariLokal(p.angka('terakhir')!))}'
                : 'belum pernah kirim',
            kanan: TombolTeks(
              'Cabut',
              () => m.pastikan(
                'Cabut HP',
                '${p['nama']} tidak bisa mengirim lokasi lagi sampai disambungkan ulang.',
                'DELETE',
                'perangkat/${p['id']}',
                kata: 'Cabut',
              ),
            ),
          ),
        for (final t in l.daftar('tempat'))
          Baris(
            t.teks('nama'),
            kanan: IkonKecil(
              Icons.delete_outline_rounded,
              'Hapus nama ${t['nama']}',
              () => m.tulis('DELETE', 'tempat/${t['id']}'),
            ),
          ),
        TombolTimeline(m),
        Align(
          alignment: Alignment.centerLeft,
          child: TombolTeks(
            'Hapus riwayat lokasi',
            () async {
              final ya = await m.pastikan(
                'Hapus riwayat lokasi',
                'Semua titik dan daftar singgah dihapus dan tidak bisa dikembalikan. Nama '
                    'tempat tetap.',
                'DELETE',
                'lokasi',
              );
              if (!ya) return;
              await Server.buangSalinan();
              await Ubin.buang();
            },
            warna: C.merah,
          ),
        ),
      ],
    );
  }

  /// Kuncinya hanya terlihat sekali, saat dibuat.
  Widget _claude(MuatState m, Peta? k) {
    Future<void> sambung() async {
      try {
        final kunci = (await Server.kirim('POST', 'claude', const {})).teks('kunci');
        if (!mounted) return;
        Widget salin(String nama, String isi) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(nama, style: kRedup),
            Row(
              children: [
                Expanded(child: SelectableText(isi, style: kIsi)),
                TombolTeks('Salin', () {
                  Clipboard.setData(ClipboardData(text: isi));
                  kabarkan(context, 'Tersalin');
                }),
              ],
            ),
          ],
        );
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            backgroundColor: C.paper,
            title: Text('Sambungkan Claude', style: kSub),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  salin('Alamat', '${Server.alamat}/mcp'),
                  const SizedBox(height: 12),
                  salin('API key', kunci),
                  const SizedBox(height: 12),
                  Text('Kunci ini hanya terlihat sekali.', style: kRedup),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Selesai', style: TextStyle(color: C.utama)),
              ),
            ],
          ),
        );
        await m.segar();
      } on GalatServer catch (e) {
        if (mounted) kabarkan(context, e.pesan);
      }
    }

    return Kotak('Claude', [
      if (k == null)
        Baris('Belum disambungkan', kanan: TombolTeks('Sambungkan', sambung, isi: true))
      else
        Baris(
          k['terakhir'] is num
              ? 'terakhir dipakai ${tglPendek(hariLokal(k.angka('terakhir')!))}'
              : 'belum pernah dipakai',
          bawah: [
            const SizedBox(height: 8),
            Row(
              children: [
                TombolTeks('Ganti kunci', () async {
                  final ya = await showDialog<bool>(
                    context: context,
                    builder: (_) => DialogIsian(
                      judul: 'Ganti kunci Claude',
                      tombol: 'Ganti',
                      bahaya: true,
                      isi: (_) => [Text('Kunci yang sekarang berhenti berlaku.', style: kIsi)],
                      simpan: (_) async {},
                    ),
                  );
                  if (ya == true) await sambung();
                }),
                const SizedBox(width: 8),
                TombolTeks('Putuskan', () => m.tulis('DELETE', 'claude'), warna: C.merah),
              ],
            ),
          ],
        ),
    ]);
  }
}

/// Impor dan ekspor riwayat lokasi sebentuk Timeline Google Maps.
class TombolTimeline extends StatefulWidget {
  final MuatState m;
  const TombolTimeline(this.m, {super.key});

  @override
  State<TombolTimeline> createState() => _TombolTimelineState();
}

class _TombolTimelineState extends State<TombolTimeline> {
  /// Yang sedang berjalan, misalnya "Mengirim 40%". Null = tidak ada.
  String? _langkah;

  void _ke(String? l) {
    if (mounted && l != _langkah) setState(() => _langkah = l);
  }

  Future<void> _jalankan(String awal, Future<String?> Function() f) async {
    if (_langkah != null) return;
    _ke(awal);
    String? kabar;
    try {
      kabar = await f();
    } on GalatServer catch (e) {
      kabar = e.pesan;
    } catch (_) {
      kabar = 'Berkasnya tidak bisa diolah. Cek ruang HP.';
    }
    _ke(null);
    if (kabar != null && mounted) kabarkan(context, kabar);
  }

  Future<void> _impor() => _jalankan('Memilih berkas', () async {
    final j = await Timeline.impor(
      maju: (b) => _ke(b >= 1 ? 'Mengimpor' : 'Mengirim ${(b * 100).floor()}%'),
    );
    if (j == null) return null;
    if (widget.m.mounted) await widget.m.segar();
    return '${j.kunjungan} kunjungan dan ${j.perjalanan} perjalanan masuk.';
  });

  Future<void> _ekspor() => _jalankan('Mengambil', () async {
    final ya = await Timeline.ekspor(
      maju: (n) => _ke('Mengambil ${(n / 1048576).toStringAsFixed(0)} MB'),
    );
    return ya ? 'Timeline.json tersimpan.' : null;
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          TombolTeks('Impor Timeline', _langkah == null ? _impor : null),
          TombolTeks('Ekspor Timeline', _langkah == null ? _ekspor : null),
        ],
      ),
      if (_langkah != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(_langkah!, style: kRedup),
        ),
    ],
  );
}

/// Keadaan sinkron: kapan terakhir, apa yang menunggu, dan apa yang ditolak.
class KartuSinkron extends StatelessWidget {
  const KartuSinkron({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([Sinkron.keadaan, Server.keadaan]),
    builder: (_, _) {
      final k = Sinkron.keadaan.value, s = Server.keadaan.value;
      return Kotak(
        'Sinkron',
        aksi: TombolTeks(
          k.jalan ? 'Sedang jalan' : 'Sinkronkan',
          k.jalan ? null : () => Sinkron.minta(segera: true),
        ),
        [
          Text(
            k.jalan
                ? k.sedang ?? 'Menyamakan catatan…'
                : k.galat ??
                      (k.terakhir == null
                          ? 'Belum disinkronkan sejak aplikasi dibuka.'
                          : 'Terakhir sama dengan web ${_kapan(k.terakhir!)}.'),
            style: kIsi.copyWith(color: !k.jalan && k.galat != null ? C.merah : null),
          ),
          if (s.antre > 0) Text('${s.antre} perubahan menunggu dikirim.', style: kRedup),
          if (k.tungguWifi > 0)
            Text('${k.tungguWifi} berkas menunggu Wi-Fi.', style: kRedup),
          if (s.ditolak.isNotEmpty)
            Baris(
              'Ditolak server',
              ket: s.ditolak.join('\n'),
              kanan: TombolTeks('Tutup', Server.lupakanDitolak),
            ),
          StatefulBuilder(
            builder: (_, ubah) => Row(
              children: [
                Centang(Sinkron.hanyaWifi, 'Berkas hanya lewat Wi-Fi', () async {
                  await Sinkron.aturWifi(!Sinkron.hanyaWifi);
                  ubah(() {});
                }),
                const SizedBox(width: 10),
                Expanded(child: Text('Rekaman, foto, dan dokumen hanya lewat Wi-Fi', style: kRedup)),
              ],
            ),
          ),
        ],
      );
    },
  );
}
