import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import '../tips.dart';

/// Layar pembuka — bilah yang mengisi, dengan tips berganti di atasnya.
///
/// ## Kenapa ada, padahal tak ada yang benar-benar dimuat
///
/// Membaca state selesai dalam hitungan puluhan milidetik, dan sinkron dengan
/// web berjalan sendiri tanpa ditunggu. Jadi bilah ini **tidak menunggu apa pun** — ia
/// jeda yang sengaja diadakan.
///
/// Alasannya bukan meniru game, melainkan ini: satu-satunya tempat yang pasti
/// dilihat SETIAP orang SETIAP hari adalah detik-detik pertama sesudah ikon
/// ditekan. Halaman bantuan tak pernah dibuka, tutorial cuma sekali seumur
/// pemakaian, dan tooltip diabaikan. Beberapa detik di sini, seratus kali,
/// mengajarkan lebih banyak daripada dokumentasi mana pun yang pernah ditulis.
///
/// Jeda ini sengaja dibuat PENDEK. Layar pembuka yang menahan orang lebih lama
/// dari yang pantas berubah dari suasana jadi hambatan, dan yang diingat
/// bukan tipsnya melainkan menunggunya.
class PembukaScreen extends StatefulWidget {
  /// Dipanggil sekali saat jeda habis.
  final VoidCallback onSelesai;

  /// Lama jeda, milidetik. Diatur di Settings.
  final int lamaMs;

  /// Tampilkan tips?
  final bool tips;

  /// Kalimat sendiri, menggantikan tips bawaan. Kosong = pakai tips aplikasi.
  final String teksSendiri;

  const PembukaScreen({
    super.key,
    required this.onSelesai,
    this.lamaMs = 3600,
    this.tips = true,
    this.teksSendiri = '',
  });

  @override
  State<PembukaScreen> createState() => _PembukaScreenState();
}

class _PembukaScreenState extends State<PembukaScreen>
    with TickerProviderStateMixin {
  /// Lama jeda. Cukup untuk membaca satu kalimat pendek dengan tenang, tak
  /// cukup untuk terasa menunggu.
  ///
  /// Dinaikkan dari 2.600 ms di 2.6.1. Sebagian tips panjangnya dua baris
  /// penuh, dan animasi masuk kalimat sengaja tertinggal di belakang judul —
  /// sisa waktu baca yang sebenarnya jauh lebih pendek daripada angka
  /// jedanya.
  /// Batas bawah 400 ms.
  ///
  /// Jeda yang lebih pendek dari ini bukan peralihan melainkan kedipan: layar
  /// sempat digambar lalu langsung diganti, dan yang terlihat cuma kerlip yang
  /// terbaca seperti aplikasi yang tersendat. Yang benar-benar ingin melewati
  /// layar pembuka mengisi 0, dan layarnya tak dibuka sama sekali.
  static const _minMs = 400;

  late final Duration _lama =
      Duration(milliseconds: widget.lamaMs.clamp(_minMs, 20000));

  late final AnimationController _bar = AnimationController(
    vsync: this,
    duration: _lama,
  );

  /// Tips yang tampil. Dipilih SEKALI di initState, bukan berganti-ganti selama
  /// layar terbuka: kalimat yang berganti sebelum sempat selesai dibaca lebih
  /// buruk daripada satu kalimat yang diam.
  /// Kalimat yang tampil.
  ///
  /// Kalimat sendiri menang atas tips bawaan, dan tidak pernah berganti. Itu
  /// memang gunanya: sebagian orang ingin melihat satu kalimat yang sama tiap
  /// membuka aplikasi.
  late final String _tips = widget.teksSendiri.trim().isNotEmpty
      ? widget.teksSendiri.trim()
      : _pilih();

  late final AnimationController _masuk = AnimationController(
    vsync: this,
    duration: Gerak.halaman,
  );

  /// Pemilihan yang ADIL antar golongan.
  ///
  /// Kalau diambil acak dari daftar datar, golongan besar muncul jauh lebih
  /// sering daripada yang kecil, dan pemakai akan merasa aplikasi cuma punya
  /// tips itu-itu saja.
  /// Golongan dipilih dulu, baru isinya.
  String _pilih() {
    final acak = Random();
    const golongan = [
      Tips.penggunaan,
      Tips.web,
      Tips.harian,
      Tips.keamanan,
      Tips.cadangan,
      Tips.santai,
    ];
    final g = golongan[acak.nextInt(golongan.length)];
    return g[acak.nextInt(g.length)];
  }

  @override
  void initState() {
    super.initState();
    _masuk.forward();
    _bar.forward().whenComplete(() {
      if (mounted) widget.onSelesai();
    });
  }

  @override
  void dispose() {
    _bar.dispose();
    _masuk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Latar(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
              child: Column(
                children: [
                  const Spacer(flex: 3),
                  _identitas(),
                  const Spacer(flex: 2),
                  // Kalimatnya boleh dimatikan. Sebagian orang ingin jedanya
                  // tetap ada sebagai peralihan yang halus, tapi tanpa
                  // kalimat yang menuntut dibaca tiap kali.
                  if (widget.tips) ...[
                    _kalimat(),
                    const SizedBox(height: 26),
                  ],
                  _bilah(),
                  const SizedBox(height: 34),
                ],
              ),
            ),
          ),
        ),
      );

  /// Nama aplikasi, memudar masuk. Tanpa logo — aplikasi ini tak punya berkas
  /// gambar apa pun, dan menambahkannya cuma demi layar pembuka bukan alasan
  /// yang cukup.
  Widget _identitas() => AnimatedBuilder(
        animation: _masuk,
        builder: (ctx, anak) {
          final t = Curves.easeOutCubic.transform(_masuk.value);
          return Opacity(
            opacity: t,
            child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: anak),
          );
        },
        child: Column(
          children: [
            Text('Personal Daily Record',
                style: kJudul, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            // Arti dari nama aplikasinya, jadi tidak ikut berubah saat fitur
            // bertambah.
            Text('Catatan harian pribadi', style: kRedup),
          ],
        ),
      );

  Widget _kalimat() => AnimatedBuilder(
        animation: _masuk,
        builder: (ctx, anak) => Opacity(
          // Sedikit tertinggal di belakang identitas — mata membaca nama dulu,
          // baru kalimatnya.
          opacity: Curves.easeOut.transform((_masuk.value * 1.6 - 0.6).clamp(0, 1)),
          child: anak,
        ),
        child: Text(
          _tips,
          textAlign: TextAlign.center,
          style: kIsi.copyWith(height: 1.6, color: C.redup),
        ),
      );

  /// Bilah yang mengisi selama jeda.
  ///
  /// Ia JUJUR: lamanya persis sama dengan lama jeda, jadi penuhnya bilah benar
  /// berarti layar ini akan pergi. Bilah palsu yang menyelesaikan diri lebih
  /// cepat lalu menggantung penuh adalah kebohongan kecil yang tak perlu.
  Widget _bilah() => AnimatedBuilder(
        animation: _bar,
        builder: (ctx, _) => ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: Curves.easeInOut.transform(_bar.value),
            minHeight: 4,
            backgroundColor: C.teks.withValues(alpha: 0.07),
            valueColor: AlwaysStoppedAnimation(C.utama),
          ),
        ),
      );
}
