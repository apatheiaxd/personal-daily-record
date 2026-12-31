import 'package:flutter/material.dart';

import '../../server.dart';
import '../../theme.dart';
import 'hari.dart';
import 'jurnal.dart';
import 'rekaman.dart';
import 'umum.dart';

// ── kartu: usulan yang menunggu jawaban ───────────────────────────────────

const _jawaban = {
  'kebiasaan': ('Tambah', 'Abaikan'),
  'pindah': ('Pindahkan', 'Biarkan'),
  'batal': ('Batalkan acaranya', 'Biarkan'),
  'acara': ('Tambah', 'Abaikan'),
  'tugas': ('Tambah', 'Abaikan'),
  'centang': ('Sudah', 'Bukan'),
  'selesai': ('Selesai', 'Belum'),
  'catatan': ('Simpan', 'Abaikan'),
};
const _terjawab = {
  'setuju': 'Sudah dicatat',
  'tolak': 'Tidak jadi',
  'basi': 'Sudah tidak berlaku',
};

(String, String) _isiKartu(Peta u) {
  final i = u.peta('isi') ?? {}, a = u.peta('acara') ?? {};
  String waktu(Peta x) => gabung([x.ada('tgl') ? tglPendek(x.teks('tgl')) : null, titik(x['jam'])], ' ');
  return switch (u.teks('jenis')) {
    'kebiasaan' => (
      'Kebiasaan baru: ${i['nama']}',
      gabung([i.teks('ukuran'), i.ada('kali') ? '${i['kali']} kali seminggu' : null, i.teks('alasan')]),
    ),
    'pindah' => (a.teks('judul'), '${waktu(a)} ke ${waktu(i)}'),
    'batal' => (a.teks('judul'), 'Batal, ${waktu(a)}'),
    'acara' => (
      'Acara baru: ${i['judul']}',
      gabung([
        i.ada('ulang')
            ? 'tiap ${i.teks('ulang').split('').map((x) => kHari[int.parse(x)]).join(', ')} ${titik(i['jam'])}'.trim()
            : waktu(i),
        i.ada('sampai') ? 'sampai ${titik(i['sampai'])}' : null,
        i.teks('tempat'),
        i.teks('alasan'),
      ]),
    ),
    'tugas' => (
      'Tugas baru: ${i['judul']}',
      gabung([
        i.ada('tgl') ? 'dikerjakan ${tglPendek(i.teks('tgl'))}' : null,
        i.ada('batas') ? 'tenggat ${tglPendek(i.teks('batas'))}' : null,
      ]),
    ),
    'centang' => ('Kebiasaan: ${u['nama']}', u.ada('tgl') ? tglPendek(u.teks('tgl')) : ''),
    'selesai' => ('Tugas: ${u.peta('tugas')?['judul'] ?? ''}', 'Ditandai selesai'),
    'catatan' => ('Catatan ${i.ada('tgl') ? tglPendek(i.teks('tgl')) : ''}'.trim(), i.teks('teks')),
    _ => (i.teks('judul'), ''),
  };
}

class Kartu extends StatelessWidget {
  final Peta u;
  final Future<void> Function(bool setuju) jawab;
  const Kartu(this.u, this.jawab, {super.key});

  @override
  Widget build(BuildContext context) {
    final (judul, isi) = _isiKartu(u);
    final (ya, tidak) = _jawaban[u.teks('jenis')] ?? ('Ya', 'Tidak');
    final sudah = _terjawab[u.teks('status')];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(judul, style: kIsi),
        if (isi.isNotEmpty) Text(isi, style: kRedup.copyWith(color: C.teks)),
        if (u.ada('bentrok'))
          Text('Bentrok dengan ${u['bentrok']}', style: kRedup.copyWith(color: C.merah)),
        if (u.ada('kutipan')) Kutip(u),
        const SizedBox(height: 8),
        if (sudah != null)
          Text(sudah, style: kRedup)
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TombolTeks(ya, () => jawab(true), isi: true),
              TombolTeks(tidak, () => jawab(false), warna: C.redup),
            ],
          ),
      ],
    );
  }
}

// ── Evaluasi ──────────────────────────────────────────────────────────────

class EvaluasiLayar extends StatefulWidget {
  final String? tgl;
  const EvaluasiLayar({super.key, this.tgl});

  @override
  State<EvaluasiLayar> createState() => _EvaluasiLayarState();
}

class _EvaluasiLayarState extends State<EvaluasiLayar> {
  late String? _tgl = widget.tgl;

  /// Usulan yang pilihannya diubah pemiliknya; selain itu ikut bawaannya.
  final _pilih = <Object?, bool>{};

  Future<void> _simpan(MuatState m, String tgl, Peta o) async {
    try {
      final j = await Server.tulis('POST', 'hari?tgl=$tgl', o);
      if (j == null && mounted) {
        kabarkan(context, 'Disimpan di HP. Dikirim saat tersambung.');
      }
    } on GalatServer catch (e) {
      if (mounted) kabarkan(context, e.pesan);
    }
  }

  @override
  Widget build(BuildContext context) => Muat(
    jalur: _tgl == null ? 'evaluasi' : 'evaluasi?tgl=$_tgl',
    lagi: (d) =>
        d.daftar('transkrip').any(sedangBerjalan) ||
            d.daftar('jurnal').any((t) => t.ada('status') && t['status'] != 'selesai')
        ? const Duration(seconds: 8)
        : null,
    isi: _isi,
  );

  List<Widget> _isi(BuildContext c, Peta d, MuatState m) {
    final tgl = d.teks('tgl'), hari = d.peta('hari') ?? {}, tema = d.peta('tema') ?? {};
    final angka = d.peta('angka') ?? {}, besok = d.peta('besok') ?? {};
    final transkrip = d.daftar('transkrip'), baca = transkrip.where(diAntrean).toList();
    final usulan = [
      for (final k in d.daftar('kebiasaan'))
        if (k.peta('usulan') case final u?) {...u, 'nama': k['nama']},
    ];
    final pilih = [
      for (final u in usulan)
        if (_pilih[u['id']] ?? u.ya('yakin')) u['id'],
    ];
    final kartu = d.daftar('kartu'), belum = d.daftar('belum'), minggu = d.peta('minggu');
    final menunggu = d.angka('menunggu') ?? 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => Lencana.menunggu.value = menunggu);
    String per(String k) => '${angka.peta(k)?['ya'] ?? 0}/${angka.peta(k)?['dari'] ?? 0}';
    final jurnal = d.daftar('jurnal'), jawaban = hari.peta('jawaban') ?? {};
    final tugasBesok = besok.daftar('tugas'), tglBesok = besok.teks('tgl');

    return [
      PilihTgl(tgl, (t) => setState(() => _tgl = t), maks: d.teks('hariIni')),
      const SizedBox(height: 10),
      Kotak(tema.ada('nama') ? tema.teks('nama') : 'Evaluasi', [
        Row(
          children: [
            for (final (n, x) in [
              ('Kebiasaan', per('kebiasaan')),
              ('Tugas', per('tugas')),
              ('Kejadian', '${angka['kejadian'] ?? 0}'),
            ])
              Expanded(
                child: Column(
                  children: [Text(x, style: kJudul), Text(n, style: kRedup)],
                ),
              ),
          ],
        ),
      ]),
      if (baca.isNotEmpty) Kotak('Rekaman', [for (final t in baca) BarisAntre(m, t)]),
      if (transkrip.isEmpty)
        Kotak('Rekaman', [
          const Kosong('Rekaman hari ini belum masuk'),
          Tombol(
            'Masukkan transkrip',
            ikon: Icons.note_add_outlined,
            onTap: () => masukkanTranskrip(m, tgl: tgl),
          ),
        ]),
      Kotak('Jurnal', jumlah: jurnal.isEmpty ? null : jurnal.length, [
        for (final j in jurnal) SatuTulisan(m, j),
        TulisJurnal(m, tgl, key: ValueKey('tulis-$tgl')),
      ]),
      if (usulan.isNotEmpty)
        Kotak('Kebiasaan', jumlah: usulan.length, [
          for (final u in usulan)
            Baris(
              u.teks('nama'),
              kiri: Centang(
                pilih.contains(u['id']),
                u.teks('nama'),
                () => setState(() => _pilih[u['id']] = !pilih.contains(u['id'])),
              ),
              bawah: [Kutip(u)],
              kanan: TombolTeks(
                'Bukan',
                () => m.tulis('POST', 'usulan', badan: {'id': u['id'], 'setuju': false}),
                warna: C.redup,
              ),
            ),
          Tombol(
            'Setujui ${pilih.length}',
            utama: true,
            onTap: pilih.isEmpty
                ? null
                : () => m.tulis('POST', 'usulan', badan: {'id': pilih, 'setuju': true}),
          ),
        ]),
      if (kartu.isNotEmpty)
        Kotak('Perlu dijawab', jumlah: kartu.length, [
          for (final u in kartu)
            Kartu(
              u,
              (ya) => m.tulis(
                'POST',
                'usulan',
                badan: {'id': u['id'], 'setuju': ya},
                ubah: (d) => (d['kartu'] as List).removeWhere((x) => x is Map && x['id'] == u['id']),
              ),
            ),
        ]),
      if (belum.isNotEmpty)
        Kotak('Belum pasti', jumlah: belum.length, [
          for (final u in belum) Baris(u.peta('isi')?.teks('judul') ?? '', bawah: [Kutip(u)]),
        ]),
      if (minggu != null) _tujuhHari(minggu),
      if (d.ada('visi')) Kotak('Visi hidup', [Text(d.teks('visi'), style: kBaca)]),
      Kotak('Hari ini', [
        Row(
          children: [
            for (var n = 1; n < 6; n++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Center(
                    child: Semantics(
                      selected: hari.angka('nilai') == n,
                      child: TombolTeks(
                        '$n',
                        () {
                          final baru = hari.angka('nilai') == n ? null : n;
                          m.tulis(
                            'POST',
                            'hari?tgl=$tgl',
                            badan: {'nilai': baru},
                            ubah: (d) => (d['hari'] as Map?)?['nilai'] = baru,
                          );
                        },
                        isi: hari.angka('nilai') == n,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (final q in (tema['tanya'] as List?) ?? const [])
          IsianDiam(
            '$q',
            jawaban.teks('$q'),
            (v) => _simpan(m, tgl, {
              'jawaban': {'$q': v},
            }),
            key: ValueKey('$tgl-$q'),
          ),
        IsianDiam(
          'Catatan',
          hari.teks('catatan'),
          (v) => _simpan(m, tgl, {'catatan': v}),
          key: ValueKey('$tgl-catatan'),
        ),
      ]),
      if (tglBesok.isNotEmpty)
        Kotak(
          'Besok, ${tglPendek(tglBesok)}',
          aksi: tugasBesok.any((t) => !t.ada('jam') && t['tgl'] == tglBesok)
              ? TombolTeks('Susun jamnya', () => _susun(m, tglBesok))
              : null,
          [
            IsianDiam(
              'Nomor satu',
              besok.teks('fokus'),
              (v) => _simpan(m, tglBesok, {'fokus': v}),
              maks: 200,
              key: ValueKey('$tglBesok-fokus'),
            ),
            for (final a in besok.daftar('acara')) barisAcara(m, a),
            for (final t in tugasBesok) barisTugas(m, t, tglBesok),
            TambahTugas(m, tglBesok),
          ],
        ),
      if (hari.ada('selesai'))
        Text('Evaluasi hari ini sudah ditutup', style: kRedup, textAlign: TextAlign.center)
      else
        Tombol(
          'Selesai',
          utama: true,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            m.tulis(
              'POST',
              'hari?tgl=$tgl',
              badan: {'selesai': true},
              pesan: 'Tersimpan',
              ubah: (d) => (d['hari'] as Map?)?['selesai'] = true,
            );
          },
        ),
    ];
  }

  Future<void> _susun(MuatState m, String tgl) async {
    try {
      final r = await Server.kirim('POST', 'susun', {'tgl': tgl}, Server.kunciBaru());
      final t = r.angka('tidakMuat') ?? 0;
      if (mounted) kabarkan(context, '${r['disusun'] ?? 0} disusun${t > 0 ? ', $t tidak muat' : ''}');
    } on GalatServer catch (e) {
      if (mounted) kabarkan(context, e.pesan);
    }
    await m.segar();
  }

  Widget _tujuhHari(Peta w) {
    final hari = w.daftar('hari');
    int jumlah(String k) => hari.fold(0, (a, x) => a + (x.peta('tugas')?.angka(k) ?? 0));
    return Kotak('Tujuh hari ini', [
      for (final k in w.daftar('kebiasaan'))
        Baris(k.teks('nama'), kanan: Text('${k['ya']}/${k['dari']}', style: kIsi)),
      Baris('Tugas selesai', kanan: Text('${jumlah('ya')}/${jumlah('dari')}', style: kIsi)),
      if (hari.any((x) => x.ada('nilai')))
        Baris('Nilai harianmu', kanan: Text(hari.map((x) => x['nilai'] ?? '-').join(' '), style: kIsi)),
    ]);
  }
}

// ── Ringkasan ─────────────────────────────────────────────────────────────

const _hal = {
  'pemahaman': 'Pemahaman',
  'kejelasan': 'Kejelasan',
  'artikulasi': 'Artikulasi',
  'konsistensi': 'Konsistensi',
  'kritis': 'Berpikir kritis',
  'kreatif': 'Berpikir kreatif',
};

String _lama(num detik) {
  final m = (detik / 60).round();
  return m < 60 ? '$m menit' : '${m ~/ 60} jam${m % 60 > 0 ? ' ${m % 60} menit' : ''}';
}

String _isiBidang(Peta b) {
  final x = b.peta('isi') ?? {};
  num n(String k) => (x[k] as num?) ?? 0;
  return switch (b.teks('id')) {
    'hari' => n('n') > 0 ? '${n('rata').toStringAsFixed(1)} dari 5, ${n('n')} hari' : 'Belum ada',
    'tidur' =>
      n('n') > 0
          ? 'rata-rata ${_lama(n('lama') * 60)}, ${n('teratur')} dari ${n('n')} malam'
          : 'Belum ada',
    'tugas' => n('dari') > 0 ? '${n('ya')} dari ${n('dari')} selesai' : 'Belum ada',
    _ => n('dari') > 0 ? '${n('ya')} dari ${n('dari')}' : 'Belum ada',
  };
}

/// Naik atau turun; warnanya selalu ditemani kata.
Widget _beda(num n, {String ket = '', int koma = 0}) {
  final a = n.abs().toStringAsFixed(koma), nol = double.parse(a) == 0;
  return Text(
    nol ? 'sama' : '${n > 0 ? 'naik' : 'turun'} $a$ket',
    style: kRedup.copyWith(
      color: nol
          ? null
          : n > 0
          ? C.hijau
          : C.merah,
    ),
  );
}

class RingkasanLayar extends StatefulWidget {
  const RingkasanLayar({super.key});

  @override
  State<RingkasanLayar> createState() => _RingkasanLayarState();
}

class _RingkasanLayarState extends State<RingkasanLayar> {
  int _n = 7;

  Widget _skor(String nama, String ket, num? poin, num? lalu) => Column(
    children: [
      Baris(
        nama,
        ket: ket,
        kanan: Row(
          children: [
            if (poin != null && lalu != null) ...[_beda(poin - lalu), const SizedBox(width: 10)],
            Text('${poin ?? '-'}', style: kBlockNama),
          ],
        ),
      ),
      if (poin != null) ...[const SizedBox(height: 7), Bilah(poin / 100, warna: C.utama)],
    ],
  );

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'ringkasan?hari=$_n',
    isi: (c, d, m) {
      final o = d.peta('meowdiscens') ?? {}, harian = d.daftar('harian');
      final baca = o.peta('membaca'), topik = o.peta('topik');
      return [
        PilihSatu([(7, '7 hari'), (30, '30 hari')], _n, (n) => setState(() => _n = n)),
        const SizedBox(height: 14),
        Kotak('Penilaian', [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('${d['total'] ?? '-'}', style: kDisplay),
              Text('/100', style: kRedup),
              const SizedBox(width: 12),
              if (d['beda'] is num)
                Expanded(child: _beda(d['beda'] as num, ket: ' dari $_n hari sebelumnya')),
            ],
          ),
          for (final x in d.daftar('bidang'))
            _skor(x.teks('nama'), _isiBidang(x), x['poin'] as num?, x['lalu'] as num?),
        ]),
        Kotak('Nilai harian', [
          if (harian.any((x) => x.ada('nilai'))) GrafikHari(harian) else const Kosong('Belum ada'),
        ]),
        if (d.daftar('kebiasaan').isNotEmpty)
          Kotak('Kebiasaan', jumlah: d.daftar('kebiasaan').length, [
            for (final k in d.daftar('kebiasaan'))
              _skor(k.teks('nama'), '${k['ya']} dari ${k['dari']}', k['poin'] as num?, k['lalu'] as num?),
          ]),
        Kotak('Meowdiscens', [
          if (o.ada('sebab') || o['hal'] == null)
            Kosong(
              o['sebab'] == 'mati' || !o.ada('sebab')
                  ? 'Meowdiscens sedang mati'
                  : 'Nomormu belum terdaftar di Meowdiscens',
            )
          else ...[
            if (o.ada('lama') && o['at'] is num)
              Text('terakhir ${tglPendek(hariLokal(o.angka('at')!))}', style: kRedup),
            Wrap(
              runSpacing: 14,
              children: [
                for (final x in o.daftar('hal'))
                  FractionallySizedBox(
                    widthFactor: 1 / 3,
                    child: Column(
                      children: [
                        Text(
                          x['rata'] is num ? (x['rata'] as num).toStringAsFixed(1) : '-',
                          style: kJudul,
                        ),
                        Text(
                          _hal[x['id']] ?? x.teks('id'),
                          style: kLabel,
                          textAlign: TextAlign.center,
                        ),
                        if (x['rata'] is num && x['lalu'] is num)
                          _beda((x['rata'] as num) - (x['lalu'] as num), koma: 1),
                      ],
                    ),
                  ),
              ],
            ),
            if (baca != null)
              Baris(
                'Membaca 7 hari',
                ketWidget: _beda(
                  (((baca['minggu'] as num? ?? 0) - (baca['lalu'] as num? ?? 0)) / 60).round(),
                  ket: ' menit',
                ),
                kanan: Text(_lama(baca['minggu'] as num? ?? 0), style: kBlockNama),
              ),
            if (topik != null)
              Baris(
                'Topik',
                ket:
                    '${topik['kuat']} kuat, ${topik['berkembang']} berkembang, '
                    '${topik['mulai']} baru mulai',
              ),
          ],
        ]),
      ];
    },
  );
}

/// Satu batang per hari, tingginya nilai 1 sampai 5. Ketuk untuk membuka
/// evaluasi hari itu.
class GrafikHari extends StatelessWidget {
  final List<Peta> harian;
  const GrafikHari(this.harian, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final x in harian)
              Expanded(
                child: Semantics(
                  button: true,
                  label:
                      '${tglPendek(x.teks('tgl'))}: '
                      '${x.ada('nilai') ? '${x['nilai']} dari 5' : 'belum dinilai'}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => HalamanWeb.buka(
                      context,
                      'Evaluasi',
                      EvaluasiLayar(tgl: x.teks('tgl')),
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        widthFactor: 0.7,
                        child: Container(
                          height: x.ada('nilai') ? (x['nilai'] as num) * 24.0 : 3,
                          decoration: BoxDecoration(
                            color: x.ada('nilai') ? C.utama : C.border,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(tglPendek(harian.first.teks('tgl')), style: kLabel)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              tglPendek(harian.last.teks('tgl')),
              style: kLabel,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    ],
  );
}
