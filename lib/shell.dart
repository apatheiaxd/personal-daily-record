import 'package:flutter/material.dart';

import 'lokasi.dart';
import 'models.dart';
import 'pembaruan.dart';
import 'screens/about.dart';
import 'screens/backup.dart';
import 'screens/catatan.dart';
import 'screens/pembaruan.dart';
import 'screens/settings.dart';
import 'screens/storage.dart';
import 'store.dart';
import 'theme.dart';

/// Kerangka aplikasi: SATU halaman, Catatan.
///
/// Sejak 8.0.0 (21 Nov 2026, perintah Hadi) Workspace, Koleksi, Sholat, dan
/// Personalitas dibuang: yang dipakai tinggal Catatan. Usap antarhalaman,
/// titik penunjuk halaman, dan susunan halaman ikut hilang karena tak ada
/// lagi halaman lain. Sidebar tetap ada untuk Settings, Storage, Backup, dan
/// About.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tawarkanPembaruan();
  }

  /// Sekali tiap aplikasi dibuka, dan hanya di HP yang sudah tersambung ke
  /// server. Gagalnya diam: yang membuka aplikasi sedang mau mencatat.
  Future<void> _tawarkanPembaruan() async {
    try {
      if (!(await Lokasi.keadaan()).tersambung) return;
      final r = await Pembaruan.cek();
      if (r == null || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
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
    } catch (_) {}
  }

  /// Hari ini = tanggal HP, disegarkan tiap aplikasi kembali ke depan.
  @override
  void didChangeAppLifecycleState(AppLifecycleState keadaan) {
    if (keadaan != AppLifecycleState.resumed || !mounted) return;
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
  Widget build(BuildContext context) => Scaffold(
    key: _scaffold,
    backgroundColor: Colors.transparent,
    drawer: _Sidebar(
      state: widget.state,
      onTema: widget.onTema,
      onKembali: _muatUlang,
    ),
    body: Latar(
      child: SafeArea(
        child: Column(
          children: [
            _BilahAtas(
              judul: 'Catatan',
              onMenu: () => _scaffold.currentState?.openDrawer(),
            ),
            Expanded(
              child: CatatanScreen(state: widget.state, tanpaAppBar: true),
            ),
          ],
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

  const _Sidebar({
    required this.state,
    required this.onTema,
    required this.onKembali,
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
