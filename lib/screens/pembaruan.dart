import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../kunci.dart';
import '../models.dart';
import '../pembaruan.dart';
import '../rekam.dart';
import '../theme.dart';
import 'about.dart' show kVersi;
import 'backup.dart' show rakitCadangan;
import 'faq.dart';

/// Memeriksa, mengunduh, dan memasang versi baru.
class PembaruanScreen extends StatefulWidget {
  final AppState state;
  const PembaruanScreen({super.key, required this.state});

  @override
  State<PembaruanScreen> createState() => _PembaruanScreenState();
}

class _PembaruanScreenState extends State<PembaruanScreen> {
  Rilis? rilis;
  bool sibuk = false;
  String? langkah;
  double? maju;
  ({String teks, Color warna})? kabar;

  @override
  void initState() {
    super.initState();
    _periksa();
  }

  Future<void> _jaga(Future<void> Function() f) async {
    if (sibuk) return;
    setState(() {
      sibuk = true;
      kabar = null;
    });
    try {
      await f();
    } catch (e) {
      kabar = (teks: '$e', warna: C.merah);
    }
    if (mounted) {
      setState(() {
        sibuk = false;
        langkah = null;
        maju = null;
      });
    }
  }

  Future<void> _periksa() => _jaga(() async {
    rilis = await Pembaruan.cek();
    if (rilis == null) kabar = (teks: 'Sudah versi terbaru.', warna: C.hijau);
  });

  void _ke(String l) {
    if (mounted) setState(() => langkah = l);
  }

  Future<void> _perbarui(Rilis r) => _jaga(() async {
    // Memasang mematikan aplikasi, dan rekaman yang berjalan ikut terputus.
    if (await Rekam.jalan()) {
      throw const GalatPembaruan(
        'Ada rekaman suara yang sedang berjalan. Hentikan dulu.',
      );
    }
    _ke('Mengunduh');
    final detak = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      final n = await Pembaruan.terunduh();
      if (mounted && langkah == 'Mengunduh') {
        setState(() => maju = (n / r.ukuran).clamp(0.0, 1.0));
      }
    });
    final String jalur;
    try {
      jalur = await Pembaruan.unduh(r);
    } finally {
      detak.cancel();
    }
    maju = null;
    _ke('Mencadangkan catatan');
    final paket = await rakitCadangan(widget.state, tanpaKunci: true);
    final cap = DateTime.now().toIso8601String().substring(0, 19);
    final ada = await Kunci.lewatDialogSistem(() async {
      await Pembaruan.cadangkan(
        'cadangan-sebelum-${r.versi}-${cap.replaceAll(':', '.')}.json',
        const JsonEncoder.withIndent('  ').convert(paket),
      );
      _ke('Membuka pemasang');
      return Pembaruan.pasang(jalur);
    });
    if (!ada) {
      kabar = (
        teks:
            'Izinkan aplikasi ini memasang pembaruan, lalu kembali ke sini '
            'dan tekan Perbarui lagi. Yang sudah diunduh tidak diulang.',
        warna: C.oranye,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final r = rilis;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: C.bg2,
        surfaceTintColor: Colors.transparent,
        title: Text('Pembaruan', style: kSub),
      ),
      body: Latar(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
          children: [
            if (kabar != null) Pesan(kabar!.teks, warna: kabar!.warna),
            Paper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Terpasang: versi $kVersi', style: kRedup),
                  if (r != null) ...[
                    const SizedBox(height: 10),
                    Text('Versi ${r.versi} tersedia', style: kBlockNama),
                    const SizedBox(height: 4),
                    Text(
                      '${(r.ukuran / 1000000).toStringAsFixed(1)} MB',
                      style: kLabel,
                    ),
                    if (r.catatan.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(r.catatan, style: kIsi),
                    ],
                  ],
                  if (langkah != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      maju == null
                          ? langkah!
                          : '$langkah ${(maju! * 100).round()}%',
                      style: kLabel,
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: maju, color: C.utama),
                  ],
                  const SizedBox(height: 16),
                  if (r != null)
                    Tombol(
                      'Perbarui',
                      ikon: Icons.system_update_rounded,
                      utama: true,
                      sibuk: sibuk,
                      onTap: sibuk ? null : () => _perbarui(r),
                    )
                  else
                    Tombol(
                      'Periksa lagi',
                      ikon: Icons.refresh_rounded,
                      sibuk: sibuk,
                      onTap: sibuk ? null : _periksa,
                    ),
                  const TautanFaq(
                    'pembaruan',
                    label: 'Apa yang terjadi saat memperbarui?',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
