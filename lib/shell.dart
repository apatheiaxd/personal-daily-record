import 'dart:async';

import 'package:flutter/material.dart';

import 'models.dart';
import 'pembaruan.dart';
import 'screens/about.dart';
import 'screens/backup.dart';
import 'screens/catatan.dart';
import 'screens/pembaruan.dart';
import 'screens/settings.dart';
import 'screens/storage.dart';
import 'screens/web/chat.dart';
import 'screens/web/evaluasi.dart';
import 'screens/web/hari.dart';
import 'screens/web/jurnal.dart';
import 'screens/web/kalender.dart';
import 'screens/web/linimasa.dart';
import 'screens/web/rekaman.dart';
import 'screens/web/setelan.dart';
import 'screens/web/umum.dart' show Lencana;
import 'server.dart';
import 'sinkron.dart';
import 'store.dart';
import 'theme.dart';

/// Kerangka aplikasi: Catatan, ditambah halaman yang datanya dari web.
///
/// Catatan tetap hidup di HP dan jalan tanpa akun. Halaman lain (sejak 9.4.0,
/// 31 Des 2026) membaca server yang sama dengan web, dan meminta masuk dulu.
/// Catatan tidak pernah dibuang saat berpindah: ia memegang keadaan rekaman
/// yang sedang berjalan.
class AppShell extends StatefulWidget {
  final AppState state;

  /// Dipanggil kalau tema berubah: main.dart membangun ulang MaterialApp.
  final VoidCallback onTema;

  const AppShell({super.key, required this.state, required this.onTema});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  final _scaffold = GlobalKey<ScaffoldState>();

  static String get _pertama {
    final h = Ingatan.baca('halaman');
    return kHalaman.any((x) => x.$1 == h) ? h! : 'catatan';
  }

  String _halaman = _pertama;

  bool _sedangCek = false;
  DateTime? _cekPada;
  (int, DateTime)? _tawar;

  Widget _layar() => switch (_halaman) {
    'kalender' => const KalenderLayar(),
    'hari' => const HariLayar(),
    'linimasa' => const LinimasaLayar(),
    'evaluasi' => const EvaluasiLayar(),
    'ringkasan' => const RingkasanLayar(),
    'jurnal' => const JurnalLayar(),
    'kebiasaan' => const KebiasaanLayar(),
    'tugas' => const TugasLayar(),
    'rekaman' => const RekamanLayar(),
    'chat' => const ChatLayar(),
    _ => const SizedBox.shrink(),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(Lencana.segarkan());
    _tawarkanPembaruan();
  }

  /// Saat aplikasi dibuka dan saat ia kembali ke depan: aplikasi yang jarang
  /// ditutup tidak boleh ketinggalan kabar. Diperiksa paling sering tiap 15
  /// menit, dan versi yang sama ditawarkan paling sering tiap jam. Gagalnya
  /// diam, lalu dicoba lagi saat dibuka berikutnya: yang membuka aplikasi
  /// sedang mau mencatat.
  Future<void> _tawarkanPembaruan() async {
    final kini = Pembaruan.jam();
    if (_sedangCek || (_cekPada != null && kini.difference(_cekPada!).inMinutes < 15)) return;
    _sedangCek = true;
    try {
      final r = await Pembaruan.cek();
      // Layar lain sedang di atas (misalnya Pembaruan sendiri), atau
      // aplikasinya baru terkunci: biarkan kesempatan berikutnya.
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _cekPada = kini;
      if (r == null) return;
      final t = _tawar;
      if (t != null && t.$1 == r.kode && kini.difference(t.$2).inMinutes < 60) return;
      _tawar = (r.kode, kini);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          // Yang bertombol menetap kalau tidak diminta pergi, dan pesan lain
          // akan mengantre di belakangnya.
          persist: false,
          content: Text('Versi ${r.versi} tersedia.'),
          action: SnackBarAction(
            label: 'Lihat',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => PembaruanScreen(state: widget.state),
              ),
            ),
          ),
        ),
      );
    } catch (_) {
    } finally {
      _sedangCek = false;
    }
  }

  /// Hari ini = tanggal HP, disegarkan tiap aplikasi kembali ke depan.
  @override
  void didChangeAppLifecycleState(AppLifecycleState keadaan) {
    if (keadaan != AppLifecycleState.resumed || !mounted) return;
    Sinkron.minta(segera: true);
    unawaited(Lencana.segarkan());
    unawaited(_tawarkanPembaruan());
    final hariIni = tanggalKunci(DateTime.now());
    if (widget.state.tanggal == hariIni) return;
    setState(() => widget.state.tanggal = hariIni);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Muat ulang tiap kali layar dari sidebar ditutup, lewat [Store.muatUlang]:
  /// cadangan yang dipulihkan di layar Backup harus langsung terlihat.
  Future<void> _muatUlang() async {
    final bool berubah;
    try {
      berubah = await Store.muatUlang(widget.state);
    } on MigrasiGagal catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(
            '${e.judul}: ${e.sebab}. '
            'Data lama tidak diubah. Tutup aplikasi lalu buka lagi untuk '
            'mencoba ulang.',
          ),
        ),
      );
      return;
    }
    if (!berubah || !mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _halaman == _pertama,
    onPopInvokedWithResult: (sudah, _) {
      if (!sudah) setState(() => _halaman = _pertama);
    },
    child: Scaffold(
      key: _scaffold,
      backgroundColor: Colors.transparent,
      drawer: _Sidebar(
        state: widget.state,
        onTema: widget.onTema,
        onKembali: _muatUlang,
        halaman: _halaman,
        onHalaman: (h) => setState(() => _halaman = h),
      ),
      body: Latar(
        child: SafeArea(
          child: Column(
            children: [
              _BilahAtas(
                judul: kHalaman.firstWhere((x) => x.$1 == _halaman).$2,
                onMenu: () => _scaffold.currentState?.openDrawer(),
              ),
              Expanded(
                child: IndexedStack(
                  sizing: StackFit.expand,
                  index: _halaman == 'catatan' ? 0 : 1,
                  children: [
                    CatatanScreen(state: widget.state, tanpaAppBar: true),
                    KeyedSubtree(key: ValueKey(_halaman), child: _layar()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Bilah atas tetap: garis tiga, judul halaman, dan aksi khusus halaman.
///
/// Judulnya berganti mengikuti halaman yang sedang tampil — itu satu-satunya
/// petunjuk posisi saat berpindah dengan usap, karena tiap halaman tak lagi
/// punya AppBar sendiri.
class _BilahAtas extends StatelessWidget {
  final String judul;
  final VoidCallback onMenu;

  const _BilahAtas({required this.judul, required this.onMenu});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: C.paper.withValues(alpha: C.gelapMode ? 0.55 : 0.6),
      border: Border(
        bottom: BorderSide(color: C.border, width: C.lebarBorder),
      ),
    ),
    padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
    child: Row(
      children: [
        IconButton(
          icon: Icon(Icons.menu_rounded, color: C.teks, size: 22),
          onPressed: onMenu,
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: 2),
        Expanded(
          child: AnimatedSwitcher(
            duration: Gerak.sedang,
            switchInCurve: Gerak.luwes,
            // Judul BERGESER ke atas saat berganti, tidak sekadar bertukar
            // di tempat. Arah geraknya yang memberi tahu bahwa halamannya
            // berpindah, bukan sekadar tulisannya yang berubah.
            transitionBuilder: (anak, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.3),
                  end: Offset.zero,
                ).animate(a),
                child: anak,
              ),
            ),
            child: Text(judul, key: ValueKey(judul), style: kSub),
          ),
        ),
      ],
    ),
  );
}

class _Sidebar extends StatelessWidget {
  final AppState state;
  final VoidCallback onTema;
  final Future<void> Function() onKembali;
  final String halaman;
  final ValueChanged<String> onHalaman;

  const _Sidebar({
    required this.state,
    required this.onTema,
    required this.onKembali,
    required this.halaman,
    required this.onHalaman,
  });

  @override
  Widget build(BuildContext context) => Drawer(
    backgroundColor: Colors.transparent,
    elevation: 0,
    child: Kaca(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 2),
              child: Text('Personal Daily Record', style: kJudul),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
              child: Text('Catatan harian pribadi', style: kRedup),
            ),
            Expanded(
              // Material transparan supaya riak sentuh ListTile terlihat.
              child: Material(
                color: Colors.transparent,
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final (k, nama, ikon) in kHalaman)
                      ListTile(
                        leading: Icon(
                          ikon,
                          size: 20,
                          color: k == halaman ? C.utama : C.teks,
                        ),
                        title: Text(
                          nama,
                          style: TextStyle(
                            fontSize: 15,
                            color: k == halaman ? C.utama : C.teks,
                            fontWeight: k == halaman ? FontWeight.w600 : null,
                          ),
                        ),
                        trailing: switch (k) {
                          'evaluasi' => ValueListenableBuilder(
                            valueListenable: Lencana.menunggu,
                            builder: (_, n, _) => n > 0
                                ? Cap('$n', C.utama, padat: true)
                                : const SizedBox.shrink(),
                          ),
                          'chat' => ValueListenableBuilder(
                            valueListenable: Lencana.tanya,
                            builder: (_, ada, _) => ada
                                ? Icon(Icons.circle, size: 9, color: C.utama)
                                : const SizedBox.shrink(),
                          ),
                          _ => null,
                        },
                        dense: true,
                        onTap: () {
                          Navigator.pop(context);
                          onHalaman(k);
                        },
                      ),
                    Divider(
                      height: 18,
                      indent: 22,
                      endIndent: 22,
                      color: C.border,
                    ),
                    _buka(
                      context,
                      Icons.tune_rounded,
                      'Settings',
                      () => SettingsScreen(state: state, onTema: onTema),
                    ),
                    _buka(
                      context,
                      Icons.folder_outlined,
                      'Storage',
                      () => const StorageScreen(),
                    ),
                    _buka(
                      context,
                      Icons.backup_outlined,
                      'Backup',
                      () => BackupScreen(state: state),
                    ),
                    _buka(
                      context,
                      Icons.info_outline_rounded,
                      'About',
                      () => const AboutScreen(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buka(
    BuildContext ctx,
    IconData ikon,
    String label,
    Widget Function() tujuan,
  ) => ListTile(
    leading: Icon(ikon, size: 20, color: C.teks),
    title: Text(label, style: TextStyle(fontSize: 15, color: C.teks)),
    dense: true,
    onTap: () async {
      Navigator.pop(ctx);
      await Navigator.push(ctx, MaterialPageRoute(builder: (_) => tujuan()));
      await onKembali();
    },
  );
}
