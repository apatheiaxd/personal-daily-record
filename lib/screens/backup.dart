import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kunci.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'faq.dart';

/// Cadangan & pemulihan.
///
/// SATU FILE: `state.json` (Catatan dan Settings) jadi satu berkas JSON.
///
/// Sejak 8.0.0 (21 Nov 2026) yang tersisa di aplikasi tinggal Catatan.
/// Cadangan tidak lagi membawa task, snapshot, atau koleksi. Cadangan lama
/// yang masih membawanya tetap bisa dipulihkan: bagian itu DIBUANG sebelum
/// ditulis, jadi fitur yang sudah dihapus tak hidup lagi lewat pemulihan.
/// Rekaman, foto, dan lampiran tinggal di folder `Data/Catatan` dan tidak
/// ikut berkas ini (sama seperti sebelumnya).
///
/// Impor sengaja MENIMPA seluruhnya, bukan menggabung.
class BackupScreen extends StatefulWidget {
  final AppState state;
  final VoidCallback? onPulih;
  const BackupScreen({super.key, required this.state, this.onPulih});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

/// Isi berkas cadangan. [tanpaKunci] membuang sidik PIN: dipakai untuk
/// cadangan yang ditaruh sendiri di folder Download, yang bisa dibaca aplikasi
/// lain, dan sidik PIN pendek bisa ditebak dengan mencoba semuanya.
Future<Map<String, dynamic>> rakitCadangan(
  AppState state, {
  bool tanpaKunci = false,
}) async {
  await Store.save(state);
  final isi = state.toJson();
  if (tanpaKunci) {
    isi['settings'] = {
      ...Map<String, dynamic>.from(isi['settings'] as Map),
      'pinSidik': '',
      'pinGaram': '',
    };
  }
  return {
    'format': 'daily-workspace-backup',
    'versi': 3,
    'dibuat': DateTime.now().toIso8601String(),
    'state': isi,
  };
}

class _BackupScreenState extends State<BackupScreen> {
  static const _ch = MethodChannel('workspace/native');
  String? pesan;
  bool baik = true;
  bool sibuk = false;

  /// Pesan hasil ekspor dan pemulihan tampil di PUNCAK daftar, sedangkan
  /// tombolnya di bawah. Begitu isinya lebih panjang dari layar, hasilnya
  /// (termasuk peringatannya) tak terlihat sama sekali tanpa digulir balik.
  final _gulir = ScrollController();

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  void _gulirKePesan() {
    if (pesan == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_gulir.hasClients) return;
      _gulir.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _ekspor() async {
    setState(() {
      sibuk = true;
      pesan = null;
    });
    try {
      final paket = await _rakitPaket();
      final teks = const JsonEncoder.withIndent('  ').convert(paket);
      final nama = 'workspace-backup-${widget.state.tanggal}.json';
      // Pemilih berkas adalah aplikasi LAIN: Android melaporkan kita `paused`
      // selama user memilih lokasi simpan. Tanpa pembungkus ini, mencadangkan
      // data justru menutup kunci aplikasi di belakang layar.
      final ok = await Kunci.lewatDialogSistem(
        () => _ch.invokeMethod<bool>('saveJson', {'nama': nama, 'isi': teks}),
      );
      if (!mounted) return;
      setState(() {
        baik = ok == true;
        pesan = ok == true
            ? 'Tersimpan sebagai $nama, ${(teks.length / 1024).round()} KB.'
            : 'Penyimpanan dibatalkan.';
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        baik = false;
        pesan = e.code == 'CANCELLED' ? 'Dibatalkan.' : (e.message ?? e.code);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        baik = false;
        pesan = e.toString();
      });
    }
    if (mounted) setState(() => sibuk = false);
    _gulirKePesan();
  }

  Future<Map<String, dynamic>> _rakitPaket() => rakitCadangan(widget.state);

  Future<void> _impor() async {
    // Menimpa seluruh data itu tak bisa dibatalkan — konfirmasinya harus
    // menyebut akibatnya, bukan sekadar "yakin?".
    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Pulihkan dari cadangan', style: kSub),
        content: Text(
          'Seluruh catatan dan setelan sekarang akan diganti oleh isi '
          'berkas cadangan. state.json yang ada sekarang disimpan dulu ke '
          'folder Arsip-lama, bukan dihapus. Task, koleksi, dan snapshot '
          'dari cadangan lama tidak dipulihkan: fiturnya sudah dihapus.\n\n'
          'Kalau ragu, ekspor dulu keadaan sekarang.',
          style: kIsi,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.samar)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Ganti seluruhnya',
              style: TextStyle(color: C.merah, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (yakin != true) return;

    setState(() {
      sibuk = true;
      pesan = null;
    });
    try {
      final raw = await Kunci.lewatDialogSistem(
        () => _ch.invokeMethod<String>('pickJson'),
      );
      if (raw == null) throw 'File tak terbaca.';
      final j = Map<String, dynamic>.from(jsonDecode(raw));
      if (j['format'] != 'daily-workspace-backup') {
        throw 'Ini bukan file cadangan Daily Workspace.';
      }

      // Semua lewat Store.pulihkanCadangan, termasuk snapshot: state ditulis
      // MENTAH (cadangan lama masih membawa Pool, dan migrasi saat dimuat
      // yang memindahkannya), yang ada di HP disimpan dulu ke Arsip-lama, dan
      // kegagalan di tengah jalan dikembalikan seperti semula. Snapshot dari
      // cadangan MENGGANTI yang ada di HP untuk tanggal yang sama: itu arti
      // "Ganti seluruhnya" yang baru disetujui, dan satu-satunya jalan yang
      // menulis ulang snapshot; Next Day tak pernah. Snapshot di HP yang tak
      // ada di cadangan dibiarkan.
      // Bagian milik fitur yang sudah dihapus dibuang SEBELUM ditulis.
      j.remove('todo');
      j.remove('koleksi');
      j.remove('snapshot');
      final st = j['state'];
      if (st is Map) {
        st['blocks'] = [];
        st.remove('pool');
      }
      await Store.pulihkanCadangan(j);

      // State di memori masih milik keadaan SEBELUM pemulihan. Dimuat ulang
      // sekarang juga dan disalin SELURUHNYA ke objek yang dipegang semua
      // halaman: kalau tidak, Ekspor sekarang (atau penyimpanan apa pun
      // sebelum aplikasi dibuka ulang) menulis data lama di atas hasil
      // pemulihan. Sampai muat ini berhasil, Store.save menolak menyimpan;
      // kalau gagal, muat ulang di shell (layar mana pun dari sidebar yang
      // ditutup) yang mengganti seluruhnya. Dilakukan juga kalau layar ini
      // sudah ditutup: state-nya milik seluruh aplikasi, bukan milik layar
      // ini.
      String? galatMuat;
      try {
        await Store.muatSesudahPulih(widget.state);
      } on MigrasiGagal catch (e) {
        galatMuat = '${e.judul}. Rincian: ${e.sebab}';
      }

      if (!mounted) return;
      setState(() {
        baik = galatMuat == null;
        pesan = galatMuat == null
            ? 'Dipulihkan: ${widget.state.catatan.length} blok catatan. '
                  'Buka ulang aplikasi supaya semuanya termuat.'
            : 'Cadangan sudah ditulis, tapi belum bisa dimuat. $galatMuat. '
                  'Tutup aplikasi lalu buka lagi untuk mencoba ulang.';
      });
      widget.onPulih?.call();
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        baik = false;
        pesan = e.code == 'CANCELLED' ? 'Dibatalkan.' : (e.message ?? e.code);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        baik = false;
        pesan = e.toString();
      });
    }
    if (mounted) setState(() => sibuk = false);
    _gulirKePesan();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text('Backup', style: kSub),
    ),
    body: Latar(
      child: ListView(
        controller: _gulir,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          if (pesan != null) Pesan(pesan!, warna: baik ? C.hijau : C.merah),

          Seksi('Simpan'),
          Paper(
            angkat: Angkat.sedang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ekspor satu berkas', style: kBlockNama),
                const SizedBox(height: 6),
                Text(
                  'Menyimpan isi catatan dan setelan jadi satu berkas JSON. '
                  'Lokasinya kamu pilih lewat pemilih berkas Android.',
                  style: kRedup,
                ),
                const SizedBox(height: 8),
                Text(
                  'Tidak ikut: rekaman, foto, dan lampiran di folder '
                  'Data/Catatan, juga folder Data/Arsip-lama. Salin folder '
                  'itu sendiri lewat file manager kalau ingin menyimpannya.',
                  key: const ValueKey('backup-tanpa-arsip'),
                  style: kRedup,
                ),
                const TautanFaq('arsip-lama'),
                const SizedBox(height: 14),
                Tombol(
                  'Ekspor sekarang',
                  ikon: Icons.upload_file_rounded,
                  utama: true,
                  sibuk: sibuk,
                  onTap: _ekspor,
                ),
              ],
            ),
          ),

          jarakSeksi,
          Seksi('Pulihkan'),
          Paper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Impor dari cadangan', style: kBlockNama),
                const SizedBox(height: 6),
                Text(
                  'Mengganti seluruh isi aplikasi, bukan menggabung.',
                  style: kRedup,
                ),
                const TautanFaq('pulihkan-mengganti'),
                const SizedBox(height: 14),
                Tombol(
                  'Pilih file cadangan',
                  ikon: Icons.settings_backup_restore_rounded,
                  warna: C.merah,
                  sibuk: sibuk,
                  onTap: _impor,
                ),
              ],
            ),
          ),

          jarakSeksi,
          Paper(
            warna: C.paperAlt,
            angkat: Angkat.rata,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kenapa perlu dicadangkan', style: kBlockNama),
                const SizedBox(height: 8),
                Text(
                  'Data tinggal di folder milik aplikasi ini. Yang punya '
                  'salinan di web hanya yang sudah tersinkron.',
                  style: kRedup,
                ),
                const TautanFaq('folder-terhapus'),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
