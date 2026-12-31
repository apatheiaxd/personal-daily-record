import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../server.dart';
import '../../theme.dart';
import 'tujuan.dart';
import 'umum.dart';

/// Tulisan yang belum tersimpan bertahan di HP, jadi pindah aplikasi atau
/// sinyal putus tidak menghilangkannya. Kuncinya ikut disimpan supaya kiriman
/// yang terulang tidak menjadi dua tulisan.
class DrafJurnal {
  static String _k(String tgl) => 'draf.jurnal.$tgl';

  static ({String teks, String kunci})? baca(String tgl) {
    try {
      final j = Peta.from(jsonDecode(Ingatan.baca(_k(tgl))!) as Map);
      return (teks: j.teks('teks'), kunci: j.teks('kunci'));
    } catch (_) {
      return null;
    }
  }

  static void tulis(String tgl, String teks) => Ingatan.tulis(
    _k(tgl),
    teks.trim().isEmpty
        ? null
        : jsonEncode({'teks': teks, 'kunci': baca(tgl)?.kunci ?? Server.kunciBaru()}),
  );
}

class TulisJurnal extends StatefulWidget {
  final MuatState m;
  final String tgl;
  const TulisJurnal(this.m, this.tgl, {super.key});

  @override
  State<TulisJurnal> createState() => _TulisJurnalState();
}

class _TulisJurnalState extends State<TulisJurnal> {
  late final _t = TextEditingController(text: DrafJurnal.baca(widget.tgl)?.teks ?? '');
  bool _sibuk = false;

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final teks = _t.text;
    if (teks.trim().isEmpty || _sibuk) return;
    setState(() => _sibuk = true);
    final ok = await widget.m.tulis(
      'POST',
      'jurnal',
      badan: {'tgl': widget.tgl, 'teks': teks, 'kunci': DrafJurnal.baca(widget.tgl)?.kunci},
    );
    if (ok) {
      DrafJurnal.tulis(widget.tgl, '');
      if (mounted) _t.clear();
    }
    if (mounted) setState(() => _sibuk = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      TextField(
        controller: _t,
        minLines: 3,
        maxLines: null,
        maxLength: 20000,
        style: kBaca,
        cursorColor: C.utama,
        onChanged: (v) {
          DrafJurnal.tulis(widget.tgl, v);
          setState(() {});
        },
        decoration: hiasIsian('', contoh: 'Tulis jurnal'),
      ),
      const SizedBox(height: 8),
      TombolTeks(
        _sibuk ? 'Menyimpan…' : 'Simpan',
        _t.text.trim().isEmpty || _sibuk ? null : _simpan,
        isi: true,
      ),
    ],
  );
}

class SatuTulisan extends StatelessWidget {
  final MuatState m;
  final Peta j;
  const SatuTulisan(this.m, this.j, {super.key});

  @override
  Widget build(BuildContext context) {
    final teks = j.teks('teks');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                gabung([
                  titik(j['jam']),
                  j.ada('status') && j['status'] != 'selesai' ? 'sedang dibaca' : null,
                ]),
                style: kRedup,
              ),
            ),
            IkonKecil(
              Icons.edit_outlined,
              'Ubah tulisan',
              () => m.form(
                DialogIsian(
                  judul: 'Ubah tulisan',
                  isi: (f) => [f.teks('teks', '', awal: teks, maks: 20000, baris: 12)],
                  simpan: (f) => m.kirimForm('POST', 'jurnal/${j['id']}', {'teks': f.nilai('teks')}),
                ),
              ),
            ),
            IkonKecil(
              Icons.delete_outline_rounded,
              'Hapus tulisan',
              () => m.pastikan(
                'Hapus tulisan',
                '"${teks.length > 120 ? '${teks.substring(0, 120).trim()}…' : teks}"',
                'DELETE',
                'jurnal/${j['id']}',
              ),
            ),
          ],
        ),
        SelectableText(teks, style: kBaca),
      ],
    );
  }
}

// ── pencarian ─────────────────────────────────────────────────────────────

/// Satu pencarian untuk rekaman dan jurnal.
class KolomCari extends StatefulWidget {
  const KolomCari({super.key});

  @override
  State<KolomCari> createState() => _KolomCariState();
}

class _KolomCariState extends State<KolomCari> with AutomaticKeepAliveClientMixin {
  final _t = TextEditingController();
  Timer? _jeda;
  List<Peta>? _hasil;
  String? _galat;
  String _untuk = '';

  @override
  bool get wantKeepAlive => _hasil != null;

  @override
  void dispose() {
    _jeda?.cancel();
    _t.dispose();
    super.dispose();
  }

  void _ubah(String _) {
    _jeda?.cancel();
    final q = _t.text.trim();
    setState(() {
      if (q.length < 2) _hasil = null;
      _galat = null;
    });
    updateKeepAlive();
    if (q.length < 2) return;
    _jeda = Timer(const Duration(milliseconds: 350), () => _cari(q));
  }

  Future<void> _cari(String q) async {
    _untuk = q;
    try {
      final r = await Server.kirim('GET', 'cari?q=${Uri.encodeQueryComponent(q)}');
      if (!mounted || _untuk != q) return;
      setState(() => _hasil = r.daftar('hasil'));
      updateKeepAlive();
    } on GalatServer catch (e) {
      if (mounted && _untuk == q) setState(() => _galat = e.pesan);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final h = _hasil;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _t,
          onChanged: _ubah,
          style: kIsi,
          cursorColor: C.utama,
          textInputAction: TextInputAction.search,
          decoration: hiasIsian('', contoh: 'Cari di rekaman dan jurnal').copyWith(
            prefixIcon: Icon(Icons.search_rounded, size: 20, color: C.samar),
            suffixIcon: _t.text.isEmpty
                ? null
                : IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: C.samar),
                    onPressed: () {
                      _t.clear();
                      _ubah('');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 14),
        if (_galat != null) Pesan(_galat!, warna: C.merah),
        if (h != null)
          Kotak('Ditemukan', jumlah: h.length == 100 ? '100+' : h.length, [
            if (h.isEmpty) const Kosong('Tidak ada'),
            for (final u in h)
              Baris(
                u.teks('teks'),
                ket: gabung([
                  tglPendek(u.teks('tgl')),
                  titik(u['jam']),
                  u.ada('jurnal') ? 'Jurnal' : u.teks('siapa'),
                ]),
                onTap: () => bukaTautan(
                  context,
                  u.ada('jurnal')
                      ? 'jurnal/${u['tgl']}/${u['jurnal']}'
                      : 'rekaman/${u['tgl']}/${u['id']}',
                ),
              ),
          ]),
      ],
    );
  }
}

// ── Jurnal ────────────────────────────────────────────────────────────────

class JurnalLayar extends StatefulWidget {
  final String? tgl;

  /// Tulisan yang dituju tautan; ditandai di daftarnya.
  final int? tuju;
  const JurnalLayar({super.key, this.tgl, this.tuju});

  @override
  State<JurnalLayar> createState() => _JurnalLayarState();
}

class _JurnalLayarState extends State<JurnalLayar> {
  late String? _tgl = widget.tgl;
  int _hal = 1;
  late String _lihat = widget.tuju != null ? 'tulisan' : Ingatan.baca('jurnal') ?? 'tulisan';
  final _kunciTuju = GlobalKey();
  bool _sudahTuju = false;

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'jurnal?lihat=$_lihat&hal=$_hal${_tgl == null ? '' : '&tgl=$_tgl'}',
    lagi: (d) => d.peta('bersih')?.ya('proses') ?? false
        ? const Duration(seconds: 4)
        : d.daftar('tulisan').any((t) => t.ada('status') && t['status'] != 'selesai')
        ? const Duration(seconds: 15)
        : null,
    isi: (c, d, m) {
      final tgl = d.teks('tgl'), hari = d.daftar('hari');
      final hal = d.angka('hal') ?? 1, dari = d.angka('dari') ?? 1;
      if (widget.tuju != null && !_sudahTuju) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final x = _kunciTuju.currentContext;
          if (x == null) return;
          _sudahTuju = true;
          Scrollable.ensureVisible(x, alignment: 0.3, duration: Gerak.sedang);
        });
      }
      return [
        const KolomCari(key: ValueKey('cari')),
        PilihSatu(
          const [('tulisan', 'Tulisanku'), ('bersih', 'Bersih'), ('mentah', 'Mentah')],
          _lihat,
          (k) {
            if (widget.tuju == null) Ingatan.tulis('jurnal', k);
            setState(() => _lihat = k);
          },
        ),
        const SizedBox(height: 8),
        PilihTgl(tgl, (t) => setState(() => _tgl = t), maks: d['kini'] as String?),
        const SizedBox(height: 10),
        if (d['bersih'] != null)
          _bersih(d.peta('bersih')!)
        else if (d['mentah'] != null)
          _mentah(c, m, d)
        else
          Kotak('Jurnal', [
            for (final j in d.daftar('tulisan'))
              Container(
                key: j.angka('id') == widget.tuju ? _kunciTuju : null,
                color: j.angka('id') == widget.tuju ? C.utama.withValues(alpha: 0.09) : null,
                child: SatuTulisan(m, j),
              ),
            TulisJurnal(m, tgl, key: ValueKey('tulis-$tgl')),
          ]),
        if ((d.angka('jumlah') ?? 0) > 0)
          Kotak(
            'Hari',
            jumlah: d['jumlah'],
            aksi: dari <= 1
                ? null
                : Row(
                    children: [
                      IkonKecil(
                        Icons.chevron_left_rounded,
                        'Halaman sebelumnya',
                        hal <= 1 ? null : () => setState(() => _hal = hal - 1),
                      ),
                      Text('$hal dari $dari', style: kRedup),
                      IkonKecil(
                        Icons.chevron_right_rounded,
                        'Halaman berikutnya',
                        hal >= dari ? null : () => setState(() => _hal = hal + 1),
                      ),
                    ],
                  ),
            [
              for (final x in hari)
                Baris(
                  tglPendek(x.teks('tgl')),
                  ketWidget: Text(
                    x.teks('cuplik'),
                    style: kRedup,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  kanan: (x.angka('n') ?? 0) > 1 ? Text('${x['n']} tulisan', style: kLabel) : null,
                  onTap: () => setState(() => _tgl = x.teks('tgl')),
                ),
            ],
          ),
      ];
    },
  );

  Widget _berjam(Object? jam, Object? sampai) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Jam(jam == null ? '-' : titik(jam)),
      if (sampai != null) Jam(titik(sampai)),
    ],
  );

  Widget _bersih(Peta d) => Kotak(
    'Bersih',
    aksi: d.ya('proses') ? Text('Sedang dirapikan', style: kRedup) : null,
    [
      if (d.daftar('baris').isEmpty) const Kosong('Belum ada catatan hari ini'),
      for (final x in d.daftar('baris'))
        Baris(x.teks('isi'), kiri: _berjam(x['jam'], x['sampai'])),
    ],
  );

  Widget _mentah(BuildContext c, MuatState m, Peta d) {
    final semua = [
      for (final x in d.daftar('mentah')) (x.ada('jam') ? x.teks('jam') : '99', true, x),
      for (final x in d.daftar('rekaman')) (x.ada('jam') ? x.teks('jam') : '99', false, x),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return Kotak('Mentah', jumlah: semua.length, [
      if (semua.isEmpty) const Kosong('Belum ada catatan hari ini'),
      for (final (_, jawaban, x) in semua)
        if (jawaban)
          Baris(
            x.teks('jawab'),
            kiri: _berjam(x['jam'], x['sampai']),
            ketWidget: Text('${x['tanya']}\ndicatat ${titik(x['dicatat'])}', style: kRedup),
            kanan: IkonKecil(
              Icons.delete_outline_rounded,
              'Hapus jawaban',
              () => m.pastikan(
                'Hapus jawaban',
                '"${x['jawab']}" ikut hilang dari jurnal bersih, dan pertanyaannya bisa '
                    'muncul lagi.',
                'DELETE',
                'mentah/${x['id']}',
              ),
            ),
          )
        else
          Baris(
            '${ribuan(x.angka('baris') ?? 0)} baris',
            ket: 'Transkrip',
            kiri: _berjam(x['jam'], x['sampai']),
            onTap: () => bukaTautan(c, 'rekaman/${x['tgl']}'),
          ),
    ]);
  }
}
