import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kunci.dart';
import '../models.dart';
import '../theme.dart';

/// Apa yang sedang diminta layar ini.
enum ModeKunci {
  /// Membuka aplikasi yang sudah terkunci.
  buka,

  /// Memasang PIN pertama kali — diketik dua kali.
  pasang,

  /// Memastikan orangnya sebelum mengubah atau mencabut kunci.
  pastikan,
}

/// Layar kunci: papan angka yang digambar sendiri.
///
/// Tidak memakai papan ketik sistem dengan sengaja. Papan ketik menutupi
/// separuh layar, membawa tombol emoji dan saran kata yang tak ada gunanya di
/// sini, dan tingginya berubah-ubah antar HP sehingga tata letaknya melompat.
/// Papan angka sendiri selalu setinggi yang kita tentukan, tombolnya sebesar
/// jempol, dan tak pernah memunculkan apa pun yang tak diminta.
class KunciScreen extends StatefulWidget {
  final Settings settings;
  final ModeKunci mode;

  /// Dipanggil kalau PIN benar (mode buka/pastikan) atau PIN baru sudah
  /// terpasang (mode pasang). Untuk [ModeKunci.pasang] isinya PIN yang dipilih.
  final void Function(String pin) onLolos;

  /// Boleh menyerah dan mundur? Saat membuka aplikasi jawabannya TIDAK —
  /// mundur dari layar kunci berarti masuk tanpa kunci.
  final bool bolehBatal;

  const KunciScreen({
    super.key,
    required this.settings,
    required this.mode,
    required this.onLolos,
    this.bolehBatal = false,
  });

  @override
  State<KunciScreen> createState() => _KunciScreenState();
}

class _KunciScreenState extends State<KunciScreen>
    with SingleTickerProviderStateMixin {
  static const _panjangMin = 4;
  static const _panjangMaks = 6;

  String pin = '';

  /// PIN pertama saat memasang. Kosong berarti masih tahap pertama.
  String pinPertama = '';

  bool sibuk = false;
  String? galat;

  /// Salah berturut-turut. Menahan sebentar sesudah beberapa kali salah membuat
  /// menebak sepuluh ribu kemungkinan lewat layar jadi mustahil dijalani
  /// manusia, tanpa pernah mengunci pemiliknya keluar selamanya.
  int salahBeruntun = 0;
  DateTime? tahanSampai;
  Timer? _detik;

  late final AnimationController _goyang = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    // Tawarkan sidik jari langsung, tanpa diminta. Kalau ia memang dipasang,
    // itulah cara tercepat masuk; menunggu user menekan ikonnya dulu cuma
    // menambah satu ketukan pada hal yang dilakukan berkali-kali sehari.
    if (widget.mode != ModeKunci.pasang && widget.settings.sidikJari) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sidikJari());
    }
  }

  @override
  void dispose() {
    _detik?.cancel();
    _goyang.dispose();
    super.dispose();
  }

  bool get _tertahan =>
      tahanSampai != null && DateTime.now().isBefore(tahanSampai!);

  int get _sisaTahan =>
      tahanSampai == null ? 0 : tahanSampai!.difference(DateTime.now()).inSeconds + 1;

  String get _judul => switch (widget.mode) {
        ModeKunci.buka => 'Masukkan PIN',
        ModeKunci.pasang =>
          pinPertama.isEmpty ? 'Buat PIN baru' : 'Ketik ulang PIN',
        ModeKunci.pastikan => 'Masukkan PIN sekarang',
      };

  String get _petunjuk => switch (widget.mode) {
        ModeKunci.buka => 'Empat sampai enam angka.',
        ModeKunci.pasang => pinPertama.isEmpty
            ? 'Empat sampai enam angka. Jangan pakai PIN yang sama '
                'dengan kartu ATM atau kunci layar, karena PIN yang dipakai '
                'di banyak tempat hanya seaman tempat terlemahnya.'
            : 'Sekali lagi, untuk memastikan tak ada angka yang salah tekan.',
        ModeKunci.pastikan => 'Diperlukan sebelum mengubah kunci.',
      };

  void _tekan(String angka) {
    if (sibuk || _tertahan || pin.length >= _panjangMaks) return;
    HapticFeedback.selectionClick();
    setState(() {
      pin += angka;
      galat = null;
    });
    // Langsung diperiksa begitu mencapai panjang maksimum; di bawah itu user
    // menekan centang sendiri, karena PIN boleh 4, 5, atau 6 angka dan kita
    // tak bisa menebak yang mana miliknya.
    if (pin.length == _panjangMaks) _kirim();
  }

  void _hapus() {
    if (sibuk || pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      pin = pin.substring(0, pin.length - 1);
      galat = null;
    });
  }

  Future<void> _kirim() async {
    if (sibuk || _tertahan) return;
    if (pin.length < _panjangMin) {
      _tolak('PIN minimal $_panjangMin angka.');
      return;
    }

    // Memasang PIN: tahap pertama cuma menyimpan, tak ada yang diperiksa.
    if (widget.mode == ModeKunci.pasang && pinPertama.isEmpty) {
      setState(() {
        pinPertama = pin;
        pin = '';
      });
      return;
    }
    if (widget.mode == ModeKunci.pasang) {
      if (pin != pinPertama) {
        setState(() {
          pinPertama = '';
          pin = '';
        });
        _tolak('Dua PIN itu berbeda. Mulai lagi dari awal.');
        return;
      }
      widget.onLolos(pin);
      return;
    }

    setState(() => sibuk = true);
    final ok = await Kunci.cocokAsync(pin, widget.settings);
    if (!mounted) return;
    setState(() => sibuk = false);

    if (ok) {
      salahBeruntun = 0;
      widget.onLolos(pin);
      return;
    }

    salahBeruntun++;
    // Dua kali pertama dimaafkan: salah tekan itu wajar. Mulai salah ketiga
    // jeda tumbuh, tapi dibatasi supaya pemiliknya sendiri tak pernah
    // terkurung lebih dari setengah menit.
    if (salahBeruntun >= 3) {
      final detik = (1 << (salahBeruntun - 3).clamp(0, 5)).clamp(1, 30);
      tahanSampai = DateTime.now().add(Duration(seconds: detik));
      _detik?.cancel();
      _detik = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() {});
        if (!_tertahan) t.cancel();
      });
    }
    _tolak('PIN salah.');
  }

  void _tolak(String pesan) {
    HapticFeedback.heavyImpact();
    setState(() {
      galat = pesan;
      pin = '';
    });
    _goyang.forward(from: 0);
  }

  /// Sedang meminta sidik jari. Menahan permintaan kedua yang tumpang tindih —
  /// dua BiometricPrompt hidup bersamaan membuat dialognya berkedip muncul-hilang
  /// dan salah satunya tak pernah terjawab.
  bool mintaJalan = false;

  Future<void> _sidikJari() async {
    if (!widget.settings.sidikJari || mintaJalan) return;
    mintaJalan = true;
    final ok = await Kunci.mintaSidikJari();
    if (!mounted) return;
    mintaJalan = false;
    if (!ok) return;
    widget.onLolos('');
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // Menutup layar kunci dengan tombol kembali berarti masuk tanpa kunci.
        canPop: widget.bolehBatal,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Latar(
            child: SafeArea(
              child: Column(
                children: [
                  if (widget.bolehBatal)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        icon: Icon(Icons.arrow_back_rounded, color: C.teks),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                    )
                  else
                    const SizedBox(height: 8),

                  Expanded(child: _kepala()),
                  _papan(),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _kepala() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 62,
              height: 62,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: C.utama.withValues(alpha: C.gelapMode ? 0.18 : 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(
                widget.mode == ModeKunci.pasang
                    ? Icons.lock_open_rounded
                    : Icons.lock_rounded,
                size: 27,
                color: C.utama,
              ),
            ),
            const SizedBox(height: 20),
            Text(_judul, style: kJudul, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(_petunjuk, style: kRedup, textAlign: TextAlign.center),
            const SizedBox(height: 26),
            _titik(),
            const SizedBox(height: 16),
            SizedBox(
              height: 40,
              child: _kabar(),
            ),
          ],
        ),
      );

  /// Titik-titik yang menandai berapa angka sudah masuk.
  ///
  /// Digoyang saat salah, bukan sekadar diberi teks merah: gerakan tertangkap
  /// mata tanpa dibaca, dan pada saat itu mata sedang berada di papan angka,
  /// bukan di tulisan.
  Widget _titik() => AnimatedBuilder(
        animation: _goyang,
        builder: (ctx, anak) => Transform.translate(
          offset: Offset(_ayun(_goyang.value) * 11, 0),
          child: anak,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_panjangMaks, (i) {
            final terisi = i < pin.length;
            final dipakai = i < _panjangMin || terisi;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.symmetric(horizontal: 7),
              width: terisi ? 14 : 11,
              height: terisi ? 14 : 11,
              decoration: BoxDecoration(
                color: terisi
                    ? (galat != null ? C.merah : C.utama)
                    : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: terisi
                      ? Colors.transparent
                      : C.teks.withValues(alpha: dipakai ? 0.28 : 0.12),
                  width: 1.6,
                ),
              ),
            );
          }),
        ),
      );

  /// Ayunan meredam: kiri-kanan tiga kali, makin kecil, berhenti di tengah.
  ///
  /// Dipakai sinus supaya kedua ujungnya jatuh persis di nol. Goyangan yang
  /// berhenti di posisi miring tidak terbaca sebagai penolakan, melainkan
  /// sebagai tata letak yang rusak.
  double _ayun(double t) => sin(t * pi * 6) * (1 - t);

  Widget _kabar() {
    if (sibuk) {
      return Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: C.utama),
        ),
      );
    }
    if (_tertahan) {
      return Center(
        child: Text('Terlalu banyak percobaan. Tunggu $_sisaTahan detik.',
            style: TextStyle(fontSize: uk(13), color: C.merah),
            textAlign: TextAlign.center),
      );
    }
    if (galat != null) {
      return Center(
        child: Text(galat!,
            style: TextStyle(fontSize: uk(13), color: C.merah),
            textAlign: TextAlign.center),
      );
    }
    if (widget.mode != ModeKunci.pasang && widget.settings.sidikJari) {
      return Center(
        child: TextButton.icon(
          onPressed: _sidikJari,
          icon: Icon(Icons.fingerprint_rounded, size: 19, color: C.utama),
          label: Text('Pakai sidik jari',
              style: TextStyle(fontSize: uk(13), color: C.utama)),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _papan() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Column(
          children: [
            for (final baris in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [for (final a in baris) _tombolAngka(a)],
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Centang hanya berguna kalau PIN-nya boleh lebih pendek dari
                // panjang maksimum; di 6 angka ia terkirim sendiri.
                _tombolIkon(
                  Icons.check_rounded,
                  pin.length >= _panjangMin ? _kirim : null,
                  warna: C.hijau,
                ),
                _tombolAngka('0'),
                _tombolIkon(Icons.backspace_outlined,
                    pin.isEmpty ? null : _hapus),
              ],
            ),
          ],
        ),
      );

  Widget _tombolAngka(String a) => _TombolPapan(
        onTap: _tertahan || sibuk ? null : () => _tekan(a),
        child: Text(a, style: angka(23, C.teks, FontWeight.w600)),
      );

  Widget _tombolIkon(IconData ikon, VoidCallback? onTap, {Color? warna}) =>
      _TombolPapan(
        onTap: _tertahan || sibuk ? null : onTap,
        child: Icon(ikon,
            size: 21,
            color: (warna ?? C.redup)
                .withValues(alpha: onTap == null ? 0.25 : 1.0)),
      );
}

/// Satu tombol papan angka. Bulat, lebar, dan berkurang saat ditekan.
class _TombolPapan extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _TombolPapan({required this.child, this.onTap});

  @override
  State<_TombolPapan> createState() => _TombolPapanState();
}

class _TombolPapanState extends State<_TombolPapan> {
  bool tekan = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: widget.onTap == null ? null : (_) => setState(() => tekan = true),
        onTapUp: widget.onTap == null ? null : (_) => setState(() => tekan = false),
        onTapCancel: () => setState(() => tekan = false),
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: AnimatedScale(
            scale: tekan ? 0.9 : 1,
            duration: const Duration(milliseconds: 110),
            child: Container(
              width: 68,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tekan
                    ? C.utama.withValues(alpha: 0.16)
                    : C.teks.withValues(alpha: 0.045),
                borderRadius: BorderRadius.circular(C.radius * 0.8),
              ),
              child: widget.child,
            ),
          ),
        ),
      );
}
