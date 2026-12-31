import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../server.dart';
import '../../theme.dart';
import 'evaluasi.dart';
import 'masuk.dart';
import 'tujuan.dart';
import 'umum.dart';

const _sebab = {
  'rem': 'AI sedang dihentikan dari konsol',
  'tanpa-kunci': 'Kunci AI belum dipasang',
  'kunci': 'Kunci AI ditolak',
  'jatah': 'Jatah AI hari ini habis',
  'penuh': 'Semua AI sedang penuh',
  'waktu': 'AI terlalu lama menjawab',
  'terputus': 'Jawabannya terputus',
};

/// Chat dengan catatan sendiri. Jawabannya disusun di server, jadi layar ini
/// butuh jaringan dan tidak memakai antrean.
class ChatLayar extends StatefulWidget {
  const ChatLayar({super.key});

  @override
  State<ChatLayar> createState() => _ChatLayarState();
}

class _ChatLayarState extends State<ChatLayar> {
  /// Yang sedang diketik bertahan walau layarnya ditinggalkan.
  static String _draf = '';

  final _t = TextEditingController(text: _draf), _gulir = ScrollController();
  int? _id;
  String _judul = '';
  List<Peta> _pesan = [];
  String? _saran, _galat;
  bool _memuat = true;
  Timer? _jam;

  bool get _tunggu => _pesan.any((p) => p['status'] == 'tunggu');

  @override
  void initState() {
    super.initState();
    _buka();
  }

  @override
  void dispose() {
    _jam?.cancel();
    _t.dispose();
    _gulir.dispose();
    super.dispose();
  }

  /// Tanpa [id]: lanjutkan pertanyaan yang sedang menunggu kalau ada.
  Future<void> _buka({int? id, bool baru = false}) async {
    if (!Server.masuk) {
      setState(() => _memuat = false);
      return;
    }
    _jam?.cancel();
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final n = id ?? (baru ? null : (await Server.kirim('POST', 'tanya', const {})).angka('id'));
      Lencana.tanya.value = false;
      final d = await Server.kirim('GET', n == null ? 'obrolan' : 'obrolan/$n');
      if (!mounted) return;
      final s = (d['saran'] as List?) ?? const [];
      setState(() {
        _id = n;
        _judul = n == null ? '' : d.teks('judul');
        _pesan = n == null ? [] : d.daftar('pesan');
        _saran = s.isEmpty ? null : '${s[Random().nextInt(s.length)]}';
        _memuat = false;
      });
      _keBawah(seketika: true);
      _pantau();
    } on GalatServer catch (e) {
      if (mounted) {
        setState(() {
          _galat = e.pesan;
          _memuat = false;
        });
      }
    }
  }

  Future<void> _segar() async {
    final id = _id;
    if (id == null) return;
    final d = await Server.kirim('GET', 'obrolan/$id');
    if (!mounted || _id != id) return;
    setState(() {
      _judul = d.teks('judul');
      _pesan = d.daftar('pesan');
    });
  }

  void _pantau() {
    _jam?.cancel();
    if (!_tunggu || _id == null) return;
    _jam = Timer(const Duration(milliseconds: 1200), () async {
      try {
        await _segar();
        if (!_tunggu) _keBawah();
      } catch (_) {
        // Dicoba lagi di putaran berikutnya.
      }
      if (mounted) _pantau();
    });
  }

  void _keBawah({bool seketika = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_gulir.hasClients) return;
        final z = _gulir.position.maxScrollExtent;
        seketika
            ? _gulir.jumpTo(z)
            : _gulir.animateTo(z, duration: Gerak.sedang, curve: Gerak.luwes);
      });

  Future<void> _kirim({Peta? tombol}) async {
    final teks = tombol?.teks('teks') ?? _t.text.trim();
    if (teks.isEmpty || _tunggu) return;
    final lama = [..._pesan], ditanya = _pesan.isNotEmpty && _pesan.last['pilihan'] != null;
    setState(() {
      _pesan = [
        ..._pesan,
        {'dari': 'aku', 'teks': teks},
        if (!ditanya) {'dari': 'ai', 'status': 'tunggu'},
      ];
      if (tombol == null) _t.text = _draf = '';
    });
    _keBawah();
    try {
      final r = await Server.kirim(
        'POST',
        _id == null ? 'obrolan' : 'obrolan/$_id',
        tombol ?? {'teks': teks},
        Server.kunciBaru(),
      );
      _id ??= r.angka('id');
      if (ditanya) await _segar();
      _keBawah();
      _pantau();
    } on GalatServer catch (e) {
      if (!mounted) return;
      setState(() {
        _pesan = lama;
        if (tombol == null && _t.text.isEmpty) _t.text = _draf = teks;
      });
      kabarkan(context, e.pesan);
    }
  }

  Future<void> _lakukan(Future<void> Function() f) async {
    try {
      await f();
      await _segar();
      _pantau();
    } on GalatServer catch (e) {
      if (mounted) kabarkan(context, e.pesan);
    }
  }

  Future<void> _lapor(Peta p) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (_) => DialogIsian(
        judul: 'Laporkan jawaban',
        tombol: 'Laporkan',
        isi: (f) {
          f.v.putIfAbsent('alasan', () => 'Salah');
          return [
            PilihSatu(
              const [
                ('Salah', 'Salah'),
                ('Mengada-ada', 'Mengada-ada'),
                ('Nggak nyambung', 'Nggak nyambung'),
                ('Lainnya', 'Lainnya'),
              ],
              f.v['alasan'],
              (a) => f.ubah(() => f.v['alasan'] = a),
            ),
            f.teks('catatan', 'Catatan', maks: 200),
          ];
        },
        simpan: (f) => Server.kirim('POST', 'lapor', {
          'pesan': p['id'],
          'alasan': f.v['alasan'],
          'catatan': f.nilai('catatan'),
        }),
      ),
    );
    if (ya != true) return;
    if (mounted) kabarkan(context, 'Laporannya masuk ke konsol');
    await _lakukan(() async {});
  }

  Future<void> _riwayat() async {
    final pilih = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const HalamanWeb('Riwayat chat', child: _Riwayat())),
    );
    if (!mounted || pilih == null) return;
    await _buka(id: pilih == 0 ? null : pilih, baru: pilih == 0);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Server.keadaan,
    builder: (_, k, _) {
      if (!k.masuk) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 40),
          children: [KartuMasuk(sesudah: _buka)],
        );
      }
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 14, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: kRedup,
                  ),
                ),
                TombolTeks('Riwayat', _riwayat, warna: C.redup),
                if (_id != null) ...[
                  const SizedBox(width: 8),
                  TombolTeks('Baru', () => _buka(baru: true)),
                ],
              ],
            ),
          ),
          Expanded(
            child: _memuat
                ? Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: C.utama))
                : ListView(
                    controller: _gulir,
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                    children: [
                      if (_galat != null) ...[
                        Pesan(_galat!, warna: C.merah),
                        Tombol('Coba lagi', onTap: () => _buka(id: _id)),
                      ],
                      for (final (i, p) in _pesan.indexed) _satu(p, i == _pesan.length - 1),
                    ],
                  ),
          ),
          _tulis(),
        ],
      );
    },
  );

  Widget _satu(Peta p, bool akhir) {
    if (p['dari'] == 'aku') {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: 48, bottom: 14),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: C.utama.withValues(alpha: C.gelapMode ? 0.22 : 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: SelectableText(p.teks('teks'), style: kIsi),
        ),
      );
    }
    final Widget isi;
    if (p['status'] == 'tunggu') {
      isi = Text('Membaca catatanmu…', style: kRedup);
    } else if (p['status'] == 'gagal') {
      isi = Row(
        children: [
          Expanded(child: Text(_sebab[p['sebab']] ?? 'AI sedang tidak menjawab', style: kIsi)),
          TombolTeks(
            'Coba lagi',
            () => _lakukan(() => Server.kirim('POST', 'obrolan/$_id/ulang', const {})),
          ),
        ],
      );
    } else {
      final pilihan = (p['pilihan'] as List?) ?? const [];
      final rujuk = p.daftar('rujuk'), kartu = p.daftar('kartu');
      isi = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(p.teks('teks'), style: kBaca),
          if (p['pilihan'] != null && akhir) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in pilihan)
                  TombolTeks('$t', () => _kirim(tombol: {'teks': '$t', 'jawab': p['id'], 'lewati': false})),
                TombolTeks(
                  'Lewati',
                  () => _kirim(tombol: {'teks': 'Lewati', 'jawab': p['id'], 'lewati': true}),
                  warna: C.redup,
                ),
              ],
            ),
          ],
          if (rujuk.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in rujuk)
                  TombolTeks(r.teks('nama'), () => bukaTautan(context, r.teks('ke')), warna: C.biru),
              ],
            ),
          ],
          if (kartu.isNotEmpty) ...[
            const SizedBox(height: 12),
            Paper(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, u) in kartu.indexed) ...[
                    if (i > 0) Divider(height: 22, color: C.border),
                    Kartu(
                      u,
                      (ya) => _lakukan(
                        () => Server.kirim('POST', 'usulan', {'id': u['id'], 'setuju': ya}),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (p.ada('lapor'))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: GestureDetector(
                onTap: p['lapor'] == 'sudah' ? null : () => _lapor(p),
                child: Text(p['lapor'] == 'sudah' ? 'Dilaporkan' : 'Laporkan', style: kLabel),
              ),
            ),
        ],
      );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 18), child: isi);
  }

  Widget _tulis() => Container(
    decoration: BoxDecoration(
      color: C.paper,
      border: Border(top: BorderSide(color: C.border)),
    ),
    padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: _t,
            minLines: 1,
            maxLines: 6,
            maxLength: 2000,
            style: kIsi,
            cursorColor: C.utama,
            onChanged: (v) => setState(() => _draf = v),
            decoration: InputDecoration(
              border: InputBorder.none,
              counterText: '',
              hintText: _saran ?? 'Tulis pesan',
              hintStyle: kIsi.copyWith(color: C.samar),
            ),
          ),
        ),
        if (_saran != null && _t.text.isEmpty)
          IconButton(
            tooltip: 'Pakai saran ini',
            icon: Icon(Icons.north_west_rounded, size: 19, color: C.samar),
            onPressed: () => setState(() => _t.text = _draf = _saran!),
          ),
        IconButton(
          tooltip: 'Kirim',
          icon: Icon(
            Icons.arrow_upward_rounded,
            color: _t.text.trim().isEmpty || _tunggu ? C.samar : C.utama,
          ),
          onPressed: _t.text.trim().isEmpty || _tunggu ? null : _kirim,
        ),
      ],
    ),
  );
}

/// Mengembalikan nomor chat yang dipilih, atau 0 untuk chat baru.
class _Riwayat extends StatelessWidget {
  const _Riwayat();

  @override
  Widget build(BuildContext context) => Muat(
    jalur: 'obrolan',
    isi: (c, d, m) {
      final o = d.daftar('obrolan');
      return [
        Kotak(
          'Riwayat',
          jumlah: o.length,
          aksi: Row(
            children: [
              if (o.length > 1) ...[
                TombolTeks(
                  'Hapus semua',
                  () => m.pastikan(
                    'Hapus semua chat',
                    '${o.length} chat terhapus dan tidak bisa dikembalikan. Yang sudah '
                        'dicatat dari chat tetap ada.',
                    'DELETE',
                    'obrolan',
                  ),
                  warna: C.merah,
                ),
                const SizedBox(width: 8),
              ],
              TombolTeks('Baru', () => Navigator.pop(c, 0), isi: true),
            ],
          ),
          [
            if (o.isEmpty) const Kosong('Belum ada'),
            for (final x in o)
              Baris(
                x.teks('judul'),
                ket: x['terakhir'] is num ? tglPendek(hariLokal(x.angka('terakhir')!)) : null,
                onTap: () => Navigator.pop(c, x.angka('id')),
                kanan: IkonKecil(
                  Icons.delete_outline_rounded,
                  'Hapus chat',
                  () => m.pastikan(
                    'Hapus chat',
                    '"${x['judul']}" tidak bisa dikembalikan. Yang sudah dicatat dari chat '
                        'tetap ada.',
                    'DELETE',
                    'obrolan/${x['id']}',
                  ),
                ),
              ),
          ],
        ),
      ];
    },
  );
}
