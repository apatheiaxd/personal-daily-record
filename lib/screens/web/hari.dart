import 'dart:async';

import 'package:flutter/material.dart';

import '../../server.dart';
import '../../theme.dart';
import '../../timeline.dart';
import 'evaluasi.dart';
import 'tujuan.dart';
import 'umum.dart';

// ── potongan bersama: usulan, tugas, acara, kebiasaan, singgah ────────────

/// Kutipan ucapan yang menjadi dasarnya; ketuk untuk membuka transkripnya.
class Kutip extends StatelessWidget {
  final Peta u;
  const Kutip(this.u, {super.key});

  @override
  Widget build(BuildContext context) {
    final bisa = u.ada('ucapan') && u.ada('tgl');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: bisa ? () => bukaTautan(context, 'rekaman/${u['tgl']}/${u['ucapan']}') : null,
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          gabung([titik(u['jam']), '"${u.teks('kutipan')}"']),
          style: kRedup.copyWith(
            fontStyle: FontStyle.italic,
            color: bisa ? C.biru : null,
          ),
        ),
      ),
    );
  }
}

void _buangUsulan(Peta d, Object? id) {
  for (final k in (d['kebiasaan'] as List?) ?? const []) {
    if (k is Map && (k['usulan'] as Map?)?['id'] == id) k['usulan'] = null;
  }
  (d['kartu'] as List?)?.removeWhere((x) => x is Map && x['id'] == id);
}

Widget barisUsulan(MuatState m, Peta u) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    const SizedBox(height: 8),
    Text('Harusnya ini sudah', style: kRedup),
    Kutip(u),
    const SizedBox(height: 8),
    Row(
      children: [
        for (final (t, ya) in const [('Sudah', true), ('Bukan', false)]) ...[
          TombolTeks(
            t,
            () => m.tulis(
              'POST',
              'usulan',
              badan: {'id': u['id'], 'setuju': ya},
              ubah: (d) => _buangUsulan(d, u['id']),
            ),
            isi: ya,
            warna: ya ? null : C.redup,
          ),
          const SizedBox(width: 8),
        ],
      ],
    ),
  ],
);

String jadwalKebiasaan(Peta k) {
  final kali = k.angka('kali');
  if (kali != null && kali > 0) return '${k.angka('sudah') ?? 0} dari $kali minggu ini';
  final h = k.teks('hari');
  return h == '0123456' ? '' : h.split('').map((x) => kHari[int.parse(x)].substring(0, 3)).join(', ');
}

Widget barisKebiasaan(MuatState m, Peta k, String tgl, {bool ringkas = false}) {
  final ya = k.angka('ya') == 1, u = k.peta('usulan'), c = k.peta('catatan');
  return Baris(
    k.teks('nama'),
    coret: ya,
    ket: gabung([k.teks('ukuran'), jadwalKebiasaan(k)]),
    onTap: ringkas ? null : () => ubahKebiasaan(m, k),
    kiri: Centang(
      ya,
      k.teks('nama'),
      () => m.tulis(
        'POST',
        'kebiasaan/${k['id']}/centang',
        badan: {'tgl': tgl, 'ya': ya ? null : true},
        ubah: (d) => _ubahDaftar(d, 'kebiasaan', k['id'], (x) => x['ya'] = ya ? null : 1),
      ),
    ),
    bawah: [
      if (u != null) barisUsulan(m, u),
      if (u == null && c != null)
        Kutip({...c, 'kutipan': c.peta('isi')?['alasan'] ?? c['kutipan']}),
    ],
    kanan: ringkas ? null : _Tujuh(k.daftar('tujuh')),
  );
}

/// Data yang tampil diubah di tempat: petanya sama dengan yang digambar.
void _ubahDaftar(Peta d, String k, Object? id, void Function(Map<Object?, Object?>) f) {
  for (final x in (d[k] as List?) ?? const []) {
    if (x is Map && x['id'] == id) f(x);
  }
}

class _Tujuh extends StatelessWidget {
  final List<Peta> hari;
  const _Tujuh(this.hari);

  @override
  Widget build(BuildContext context) => Semantics(
    label: '7 hari terakhir: ${hari.where((x) => x.angka('ya') == 1).length} kali',
    child: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final x in hari)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(left: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: x.angka('ya') == 1
                    ? C.hijau
                    : x.ya('berlaku')
                    ? C.border
                    : Colors.transparent,
                border: x.ya('berlaku') || x.angka('ya') == 1
                    ? null
                    : Border.all(color: C.border),
              ),
            ),
        ],
      ),
    ),
  );
}

Future<void> ubahKebiasaan(MuatState m, [Peta? k]) => m.form(
  DialogIsian(
    judul: k == null ? 'Kebiasaan baru' : 'Ubah kebiasaan',
    isi: (f) => [
      f.teks('nama', 'Nama', awal: k?['nama'], maks: 80),
      f.teks('ukuran', 'Ukurannya', awal: k?['ukuran'], contoh: 'minimal 20 menit'),
      f.hari('hari', 'Hari', awal: k == null ? '0123456' : k.teks('hari')),
      f.pilihan<int>('kali', 'Atau berapa kali seminggu', [
        (null, 'Menurut hari di atas'),
        for (var n = 1; n < 7; n++) (n, '$n kali seminggu'),
      ], awal: (k?.angka('kali') ?? 0) > 0 ? k!.angka('kali') : null),
    ],
    simpan: (f) => m.kirimForm('POST', k == null ? 'kebiasaan' : 'kebiasaan/${k['id']}', {
      'nama': f.nilai('nama'),
      'ukuran': f.nilai('ukuran'),
      'hari': f.v['hari'],
      'kali': f.v['kali'],
    }),
    hapus: k == null
        ? null
        : () => m.pastikan(
            'Hapus kebiasaan',
            '"${k['nama']}" berhenti dicatat. Catatan lamanya tetap tersimpan.',
            'DELETE',
            'kebiasaan/${k['id']}',
          ),
  ),
);

Widget barisAcara(MuatState m, Peta a) => Baris(
  a.teks('judul'),
  kiri: Jam(
    a.ada('jam')
        ? titik(a['jam'])
        : a.ada('samar')
        ? besarkan(a.teks('samar'))
        : 'Seharian',
  ),
  ket: gabung([
    a.ada('sampai') ? 'sampai ${titik(a['sampai'])}' : null,
    a.teks('tempat'),
    a.ada('pindah') ? 'dipindah' : null,
    a.angka('cek') == 1 ? 'perlu dicek' : null,
  ]),
  onTap: () => ubahAcara(m, a: a),
);

Widget barisTugas(MuatState m, Peta t, String hariIni) {
  final selesai = t.ada('selesai'), tgl = t['tgl'] as String?, batas = t['batas'] as String?;
  final lewat = batas != null && batas.compareTo(hariIni) < 0;
  final menunggu = t['id'] == null;
  return Baris(
    t.teks('judul'),
    coret: selesai,
    onTap: menunggu ? null : () => ubahTugas(m, t: t),
    kiri: Centang(
      selesai,
      t.teks('judul'),
      menunggu
          ? null
          : () => m.tulis(
              'POST',
              'tugas/${t['id']}/selesai',
              badan: {'ya': !selesai},
              ubah: (d) {
                for (final k in const ['tugas', 'belum', 'selesai']) {
                  _ubahDaftar(d, k, t['id'], (x) => x['selesai'] = !selesai);
                }
              },
            ),
    ),
    ketWidget: menunggu
        ? Text('menunggu dikirim', style: kRedup)
        : selesai
        ? null
        : Text.rich(
            TextSpan(
              style: kRedup,
              text: gabung([
                t.ada('jam')
                    ? '${tgl == null || tgl == hariIni ? '' : '${tglPendek(tgl)} '}${titik(t['jam'])}'
                    : tgl != null && tgl != hariIni
                    ? tglPendek(tgl)
                    : null,
                t.ada('menit') ? '${t['menit']} menit' : null,
                if (batas != null && !lewat) 'tenggat ${tglPendek(batas)}',
              ]),
              children: [
                if (lewat)
                  TextSpan(
                    text: ' lewat tenggat ${tglPendek(batas)}',
                    style: TextStyle(color: C.merah),
                  ),
              ],
            ),
          ),
  );
}

Future<void> ubahTugas(MuatState m, {Peta? t, String? tgl}) => m.form(
  DialogIsian(
    judul: t == null ? 'Tugas baru' : 'Ubah tugas',
    isi: (f) => [
      f.teks('judul', 'Tugas', awal: t?['judul'], maks: 200),
      f.dua(
        f.tanggal('tgl', 'Dikerjakan', awal: t == null ? tgl : t['tgl']),
        f.jam('jam', 'Jam', awal: t?['jam']),
      ),
      f.dua(
        f.tanggal('batas', 'Tenggat', awal: t?['batas']),
        f.teks('menit', 'Lama (menit)', awal: t?['menit'], maks: 3, jenis: TextInputType.number),
      ),
    ],
    simpan: (f) => m.kirimForm('POST', t == null ? 'tugas' : 'tugas/${t['id']}', {
      'judul': f.nilai('judul'),
      'tgl': f.v['tgl'] ?? '',
      'jam': f.v['jam'] ?? '',
      'batas': f.v['batas'] ?? '',
      'menit': f.nilai('menit'),
    }),
    hapus: t == null
        ? null
        : () => m.pastikan('Hapus tugas', '"${t['judul']}"', 'DELETE', 'tugas/${t['id']}'),
  ),
);

Future<void> ubahAcara(MuatState m, {Peta? a, String? tgl, String? jam}) {
  final ulang = a?.teks('ulang') ?? '';
  return m.form(
    DialogIsian(
      judul: a == null ? 'Acara baru' : 'Ubah acara',
      isi: (f) {
        // Satu kejadian hanya bisa dipindah waktunya; nama, tempat, dan
        // pengulangannya berlaku untuk semuanya.
        final satu = ulang.isNotEmpty && (f.v['satu'] ?? true) == true;
        return [
          f.teks('judul', 'Nama', awal: a?['judul'], mati: satu),
          f.tanggal(
            'tgl',
            'Tanggal',
            awal: a?['tgl'] ?? tgl ?? hariIniLokal(),
            wajib: true,
            mati: ulang.isNotEmpty && !satu,
          ),
          f.dua(
            f.jam('jam', 'Mulai', awal: a?['jam'] ?? jam),
            f.jam('sampai', 'Selesai', awal: a?['sampai'], mati: satu),
          ),
          f.teks('tempat', 'Tempat', awal: a?['tempat'], mati: satu),
          f.hari('ulang', 'Berulang tiap', awal: ulang, mati: satu),
          if (ulang.isNotEmpty)
            f.saklar('satu', 'Hanya ${tglPendek(a!.teks('tgl'))}', awal: true),
        ];
      },
      simpan: (f) {
        final jam = f.v['jam'] ?? '';
        if (a != null && ulang.isNotEmpty && f.v['satu'] == true) {
          return m.kirimForm('POST', 'acara/${a['id']}', {
            'satu': true,
            'asal': a['asal'],
            'tgl': f.v['tgl'],
            'jam': jam,
          });
        }
        return m.kirimForm('POST', a == null ? 'acara' : 'acara/${a['id']}', {
          'judul': f.nilai('judul'),
          'jam': jam,
          'sampai': f.v['sampai'] ?? '',
          'tempat': f.nilai('tempat'),
          'ulang': f.v['ulang'],
          if (ulang.isEmpty) 'tgl': f.v['tgl'],
        });
      },
      hapus: a == null ? null : () => _hapusAcara(m, a, ulang.isNotEmpty),
    ),
  );
}

Future<void> _hapusAcara(MuatState m, Peta a, bool berulang) => berulang
    ? m.form(
        DialogIsian(
          judul: 'Hapus acara',
          tombol: 'Hapus',
          bahaya: true,
          isi: (f) => [
            Text('"${a['judul']}" berulang tiap minggu.', style: kIsi),
            f.saklar('satu', 'Hanya ${tglPendek(a.teks('tgl'))}', awal: true),
          ],
          simpan: (f) => m.kirimForm(
            'DELETE',
            'acara/${a['id']}${f.v['satu'] == true ? '?asal=${a['asal']}' : ''}',
          ),
        ),
      )
    : m.pastikan(
        'Hapus acara',
        '"${a['judul']}", ${tglPendek(a.teks('tgl'))}.',
        'DELETE',
        'acara/${a['id']}',
      );

/// Nama cukup sekali; tempat yang sama dikenali di hari lain.
Future<void> namaiTempat(MuatState m, Peta x) => m.form(
  DialogIsian(
    judul: x.ada('nama') || x.ada('namaPeta') ? namaTempat(x) : 'Beri nama tempat',
    isi: (f) => [
      Text(
        '${tglPendek(x.teks('tgl'))}, ${titik(x['jam'])} sampai ${titik(x['sampai'])}',
        style: kRedup,
      ),
      if (x.ada('placeId'))
        Align(
          alignment: Alignment.centerLeft,
          child: TombolTeks('Lihat di Google Maps', () => unawaited(Timeline.bukaPeta(x))),
        ),
      if (!x.ada('nama') && x.ada('namaPeta'))
        Text('Nama ini dari peta. Simpan kalau benar, atau ganti.', style: kRedup),
      // Nama dari peta tinggal disetujui; panjangnya dibatasi server.
      f.teks(
        'nama',
        'Nama tempat',
        awal: x.ada('nama') ? x['nama'] : x.teks('namaPeta').characters.take(60).toString(),
        maks: 60,
      ),
    ],
    simpan: (f) => m.kirimForm('POST', 'singgah/${x['id']}', {'nama': f.nilai('nama')}),
  ),
);

class TambahTugas extends StatefulWidget {
  final MuatState m;
  final String tgl;
  const TambahTugas(this.m, this.tgl, {super.key});

  @override
  State<TambahTugas> createState() => _TambahTugasState();
}

class _TambahTugasState extends State<TambahTugas> {
  final _t = TextEditingController();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _kirim() {
    final judul = _t.text.trim();
    if (judul.isEmpty) return;
    _t.clear();
    widget.m.tulis(
      'POST',
      'tugas',
      badan: {'judul': judul, 'tgl': widget.tgl},
      ubah: (d) {
        final l = d['tugas'] ?? d.peta('besok')?['tugas'];
        if (l is List) l.add({'id': null, 'judul': judul, 'tgl': widget.tgl});
      },
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: _t,
          maxLength: 200,
          style: kIsi,
          cursorColor: C.utama,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _kirim(),
          decoration: hiasIsian('', contoh: 'Tambah tugas'),
        ),
      ),
      const SizedBox(width: 8),
      TombolTeks('Tambah', _kirim),
    ],
  );
}

// ── Hari ini ──────────────────────────────────────────────────────────────

class HariLayar extends StatefulWidget {
  final String? tgl;
  const HariLayar({super.key, this.tgl});

  @override
  State<HariLayar> createState() => _HariLayarState();
}

class _HariLayarState extends State<HariLayar> {
  late String? _tgl = widget.tgl;

  @override
  Widget build(BuildContext context) => Muat(
    jalur: _tgl == null ? 'hari' : 'hari?tgl=$_tgl',
    isi: (c, d, m) {
      final tgl = d.teks('tgl'), hari = d.peta('hari') ?? {}, angka = d.peta('angka') ?? {};
      final menunggu = d.angka('menunggu') ?? 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => Lencana.menunggu.value = menunggu);
      final tugas = d.daftar('tugas'), acara = d.daftar('acara');
      final jadwal = [
        ...acara,
        for (final t in tugas)
          if (t.ada('jam') && t['tgl'] == tgl && !t.ada('selesai')) {...t, 'dariTugas': true},
      ]..sort((a, b) => a.teks('jam').compareTo(b.teks('jam')));
      final singgah = d.daftar('singgah');
      String per(String k) => '${angka.peta(k)?['ya'] ?? 0}/${angka.peta(k)?['dari'] ?? 0}';
      final tema = d.peta('tema')?.teks('nama') ?? '';
      return [
        PilihTgl(tgl, (t) => setState(() => _tgl = t)),
        const SizedBox(height: 10),
        Kotak(tema.isEmpty ? 'Brief' : tema, [
          if (hari.ada('fokus')) Text(hari.teks('fokus'), style: kBlockNama),
          Text(d.peta('brief')?.teks('teks') ?? '', style: kBaca),
        ]),
        if (menunggu > 0) ...[
          Paper(
            onTap: () => HalamanWeb.buka(c, 'Evaluasi', EvaluasiLayar(tgl: tgl)).then((_) => m.segar()),
            child: Row(
              children: [
                Expanded(child: Text('$menunggu menunggu jawabanmu', style: kIsi)),
                Icon(Icons.chevron_right_rounded, color: C.utama),
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        Kotak(
          'Jadwal',
          jumlah: jadwal.length,
          aksi: TombolTeks('Tambah', () => ubahAcara(m, tgl: tgl)),
          [
            if (jadwal.isEmpty) const Kosong('Kosong'),
            for (final a in jadwal)
              if (a['dariTugas'] == true)
                Baris(
                  a.teks('judul'),
                  ket: 'tugas',
                  kiri: Jam(titik(a['jam'])),
                  onTap: () => ubahTugas(m, t: a),
                )
              else
                barisAcara(m, a),
          ],
        ),
        if (singgah.isNotEmpty)
          Kotak(
            'Lokasi',
            jumlah: singgah.length,
            aksi: TombolTeks('Peta', () => bukaTautan(c, 'linimasa/$tgl')),
            [
            for (final x in singgah)
              Baris(
                namaTempat(x),
                ket: 'sampai ${titik(x['sampai'])}',
                kiri: Jam(titik(x['jam'])),
                onTap: () => namaiTempat(m, {'tgl': tgl, ...x}),
              ),
            ],
          ),
        Kotak('Tugas', jumlah: per('tugas'), [
          for (final t in tugas) barisTugas(m, t, tgl),
          TambahTugas(m, tgl),
        ]),
        Kotak('Kebiasaan', jumlah: per('kebiasaan'), [
          if (d.daftar('kebiasaan').isEmpty) const Kosong('Belum ada'),
          for (final k in d.daftar('kebiasaan')) barisKebiasaan(m, k, tgl, ringkas: true),
        ]),
      ];
    },
  );
}

// ── Tugas ─────────────────────────────────────────────────────────────────

class TugasLayar extends StatelessWidget {
  const TugasLayar({super.key});

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'tugas',
    isi: (c, d, m) {
      final hariIni = d.teks('hariIni'), belum = d.daftar('belum'), selesai = d.daftar('selesai');
      return [
        Kotak(
          'Belum',
          jumlah: belum.length,
          aksi: TombolTeks('Tambah', () => ubahTugas(m), isi: true),
          [
            if (belum.isEmpty) const Kosong('Kosong'),
            for (final t in belum) barisTugas(m, t, hariIni),
          ],
        ),
        if (selesai.isNotEmpty)
          Kotak('Selesai', jumlah: selesai.length, [
            for (final t in selesai) barisTugas(m, t, hariIni),
          ]),
      ];
    },
  );
}

// ── Kebiasaan ─────────────────────────────────────────────────────────────

class KebiasaanLayar extends StatefulWidget {
  final String? tgl;
  const KebiasaanLayar({super.key, this.tgl});

  @override
  State<KebiasaanLayar> createState() => _KebiasaanLayarState();
}

class _KebiasaanLayarState extends State<KebiasaanLayar> {
  late String? _tgl = widget.tgl;

  @override
  Widget build(BuildContext context) => Muat(
    jalur: _tgl == null ? 'kebiasaan' : 'kebiasaan?tgl=$_tgl',
    isi: (c, d, m) {
      final tgl = d.teks('tgl'), k = d.daftar('kebiasaan'), lain = d.daftar('lain');
      return [
        PilihTgl(tgl, (t) => setState(() => _tgl = t), maks: d.teks('hariIni')),
        const SizedBox(height: 10),
        Kotak(
          'Hari ini',
          jumlah: k.length,
          aksi: TombolTeks('Tambah', () => ubahKebiasaan(m), isi: true),
          [
            if (k.isEmpty) const Kosong('Belum ada'),
            for (final x in k) barisKebiasaan(m, x, tgl),
          ],
        ),
        if (lain.isNotEmpty)
          Kotak('Tidak hari ini', jumlah: lain.length, [
            for (final x in lain)
              Baris(
                x.teks('nama'),
                ket: gabung([x.teks('ukuran'), jadwalKebiasaan(x)]),
                onTap: () => ubahKebiasaan(m, x),
              ),
          ]),
      ];
    },
  );
}
