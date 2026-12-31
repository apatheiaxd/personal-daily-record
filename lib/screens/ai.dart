import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai.dart';
import '../berkas.dart';
import '../models.dart';
import '../theme.dart';
import 'faq.dart';

/// Tempat alamat, kunci, dan nama model AI milik pemakai sendiri.
class AIScreen extends StatefulWidget {
  const AIScreen({super.key});

  @override
  State<AIScreen> createState() => _AIScreenState();
}

class _AIScreenState extends State<AIScreen> {
  late final _alamat = TextEditingController(text: AI.setelan.value.alamat);
  late final _kunci = TextEditingController(text: AI.setelan.value.kunci);
  late final _teks = TextEditingController(text: AI.setelan.value.modelTeks);
  late final _suara = TextEditingController(text: AI.setelan.value.modelSuara);

  bool lihat = false;
  bool sibuk = false;
  ({String teks, bool galat})? kabar;

  @override
  void dispose() {
    _alamat.dispose();
    _kunci.dispose();
    _teks.dispose();
    _suara.dispose();
    super.dispose();
  }

  Future<void> _jalankan(Future<String> Function() f) async {
    if (sibuk) return;
    setState(() {
      sibuk = true;
      kabar = null;
    });
    try {
      final p = await f();
      if (mounted) setState(() => kabar = (teks: p, galat: false));
    } catch (e) {
      if (mounted) setState(() => kabar = (teks: '$e', galat: true));
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  Future<void> _simpan() => _jalankan(() async {
    final s = SetelanAI(
      alamat: _alamat.text,
      kunci: _kunci.text,
      modelTeks: _teks.text,
      modelSuara: _suara.text,
    ).rapi();
    await AI.simpan(s);
    _alamat.text = s.alamat;
    if (!s.bisaTeks) return 'Tersimpan.';
    // Dicoba sekali dengan kalimat pendek, bukan dengan isi catatan.
    try {
      await PermintaanAI(s).teks('Jawab satu kata saja.', 'Tes. Jawab: siap');
    } on GalatAI catch (e) {
      throw GalatAI('Tersimpan, tapi percobaannya gagal. ${e.pesan}');
    }
    return 'Tersimpan, dan AI-nya menjawab.';
  });

  Future<void> _hapus() => _jalankan(() async {
    await AI.hapus();
    for (final c in [_alamat, _kunci, _teks, _suara]) {
      c.clear();
    }
    return 'Kuncinya sudah dihapus dari HP ini.';
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text('AI', style: kSub),
    ),
    body: Latar(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: [
          if (kabar != null)
            Pesan(kabar!.teks, warna: kabar!.galat ? C.merah : C.hijau),
          Paper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pakai kunci API milikmu sendiri untuk mentranskrip rekaman, '
                  'merapikan, dan meringkas catatan. Biayanya mengikuti '
                  'penyedia yang kamu pilih.',
                  style: kIsi,
                ),
                const TautanFaq('ai-kunci', label: 'Apa yang dikirim ke AI?'),
              ],
            ),
          ),
          jarakSeksi,
          Seksi('Penyedia'),
          Paper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _isian(
                  _alamat,
                  'Alamat API',
                  'https://api.openai.com/v1',
                  jenis: TextInputType.url,
                ),
                const SizedBox(height: 6),
                Text(
                  'Penyedia mana pun yang mengikuti bentuk API OpenAI.',
                  style: kLabel,
                ),
                const SizedBox(height: 14),
                _isian(
                  _kunci,
                  'Kunci API',
                  'sk-...',
                  rahasia: !lihat,
                  ekor: IconButton(
                    tooltip: lihat ? 'Sembunyikan' : 'Tampilkan',
                    icon: Icon(
                      lihat
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: C.redup,
                    ),
                    onPressed: () => setState(() => lihat = !lihat),
                  ),
                ),
                const SizedBox(height: 14),
                _isian(_teks, 'Model teks', 'untuk rapikan dan ringkas'),
                const SizedBox(height: 14),
                _isian(_suara, 'Model suara', 'untuk transkrip rekaman'),
                const SizedBox(height: 6),
                Text(
                  'Nama modelnya ada di halaman penyedia. Kosongkan yang tidak '
                  'dipakai.',
                  style: kLabel,
                ),
                const SizedBox(height: 16),
                Tombol(
                  'Simpan dan coba',
                  ikon: Icons.check_rounded,
                  utama: true,
                  sibuk: sibuk,
                  onTap: sibuk ? null : _simpan,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder(
            valueListenable: AI.setelan,
            builder: (_, s, _) => s.kunci.isEmpty
                ? const SizedBox.shrink()
                : Tombol(
                    'Hapus kunci',
                    ikon: Icons.delete_outline_rounded,
                    warna: C.merah,
                    onTap: sibuk ? null : _hapus,
                  ),
          ),
        ],
      ),
    ),
  );

  Widget _isian(
    TextEditingController c,
    String label,
    String petunjuk, {
    TextInputType? jenis,
    bool rahasia = false,
    Widget? ekor,
  }) => TextField(
    controller: c,
    style: kIsi,
    keyboardType: jenis,
    obscureText: rahasia,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: label,
      labelStyle: kLabel,
      hintText: petunjuk,
      hintStyle: kRedup,
      suffixIcon: ekor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(C.radius * 0.6),
      ),
    ),
  );
}

/// Rapikan atau ringkas [isi]. Mengembalikan teks yang diminta untuk
/// ditambahkan ke catatan, atau null. Catatan aslinya tidak pernah diubah.
Future<String?> aiUntukCatatan(BuildContext context, String isi) async {
  final s = AI.setelan.value;
  if (!s.bisaTeks) {
    await _keSetelan(context, 'Isi alamat, kunci, dan model teksnya dulu.');
    return null;
  }
  if (isi.trim().isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Catatannya masih kosong.')));
    return null;
  }
  final ringkas = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Kaca(
      radius: 20,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
              child: Text(
                'Isi catatan ini dikirim ke ${s.tujuan}.',
                style: kRedup,
              ),
            ),
            ListTile(
              leading: Icon(Icons.auto_fix_high_rounded, size: 20, color: C.teks),
              title: Text('Rapikan', style: kIsi),
              onTap: () => Navigator.pop(ctx, false),
            ),
            ListTile(
              leading: Icon(Icons.short_text_rounded, size: 20, color: C.teks),
              title: Text('Ringkas', style: kIsi),
              onTap: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (ringkas == null || !context.mounted) return null;
  final p = PermintaanAI(s);
  return _kerjakan(
    context,
    p,
    ringkas ? 'Ringkasan' : 'Hasil rapikan',
    () => p.teks(ringkas ? kPerintahRingkas : kPerintahRapikan, isi),
  );
}

/// Transkrip satu rekaman. Mengembalikan teks untuk ditambahkan ke catatan.
Future<String?> aiTranskrip(BuildContext context, Rekaman r) async {
  final s = AI.setelan.value;
  if (!s.bisaSuara) {
    await _keSetelan(context, 'Isi alamat, kunci, dan model suaranya dulu.');
    return null;
  }
  final f = File(r.berkas);
  final ukuran = await f.exists() ? await f.length() : 0;
  if (!context.mounted) return null;
  final besar = ukuran > 25 * 1000 * 1000;
  final ya = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.paper,
      title: Text('Transkrip rekaman?', style: kSub),
      content: Text(
        'Rekaman ${r.durasi} (${BerkasMasuk.ukuranTeks(ukuran)}) dikirim ke '
        '${s.tujuan}.'
        '${besar ? '\n\nBanyak penyedia membatasi 25 MB, kira-kira 34 menit. '
                  'Yang ini lebih besar, jadi mungkin ditolak.' : ''}',
        style: kRedup.copyWith(height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Batal', style: TextStyle(color: C.redup)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('Kirim', style: TextStyle(color: C.utama)),
        ),
      ],
    ),
  );
  if (ya != true || !context.mounted) return null;
  final p = PermintaanAI(s);
  return _kerjakan(context, p, 'Transkrip', () => p.suara(f));
}

Future<void> _keSetelan(BuildContext context, String sebab) async {
  final ya = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.paper,
      title: Text('AI belum diatur', style: kSub),
      content: Text(sebab, style: kRedup.copyWith(height: 1.5)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Nanti', style: TextStyle(color: C.redup)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('Atur', style: TextStyle(color: C.utama)),
        ),
      ],
    ),
  );
  if (ya == true && context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const AIScreen()),
    );
  }
}

/// Tunggu sambil bisa dibatalkan, lalu tampilkan hasilnya untuk ditinjau.
Future<String?> _kerjakan(
  BuildContext context,
  PermintaanAI p,
  String judul,
  Future<String> Function() f,
) async {
  final nav = Navigator.of(context, rootNavigator: true);
  var menunggu = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      onPopInvokedWithResult: (_, _) {
        if (menunggu) p.batal();
      },
      child: AlertDialog(
        backgroundColor: C.paper,
        content: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: C.utama),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text('Menunggu jawaban AI', style: kIsi)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
        ],
      ),
    ),
  ).whenComplete(() => menunggu = false);

  String? hasil;
  String? galat;
  try {
    hasil = await f();
  } catch (e) {
    galat = '$e';
  }
  // Dialognya sudah tutup sendiri kalau dibatalkan; menutup lagi akan membuang
  // halaman di bawahnya.
  if (!menunggu) return null;
  menunggu = false;
  nav.pop();
  if (!context.mounted) return null;

  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.paper,
      title: Text(galat == null ? judul : 'Belum berhasil', style: kSub),
      content: SingleChildScrollView(
        child: SelectableText(galat ?? hasil!, style: kIsi),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text('Tutup', style: TextStyle(color: C.redup)),
        ),
        if (hasil != null) ...[
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: hasil!)),
            child: Text('Salin', style: TextStyle(color: C.teks)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, '$judul\n$hasil'),
            child: Text('Tambahkan', style: TextStyle(color: C.utama)),
          ),
        ],
      ],
    ),
  );
}
