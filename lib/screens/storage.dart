import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import '../theme.dart';
import 'faq.dart';

/// Halaman Storage — menunjukkan DI MANA file-file itu berada.
///
/// Aplikasi ini menyimpan datanya sebagai file biasa (JSON dan teks), dan itu
/// memang dimaksudkan untuk dibaca dari luar (disalin ke laptop, diarsipkan,
/// dibaca orang lain). Tanpa halaman ini, path-nya tersembunyi di dalam
/// Android dan seluruh niat "cadangan yang bisa dibaca" jadi sia-sia.
class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  String? dataDir;
  int jumlahFile = 0;
  int totalByte = 0;
  bool memuat = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final lokasi = await Store.lokasiData();
    var n = 0, b = 0;
    try {
      final d = Directory(lokasi);
      if (await d.exists()) {
        await for (final e in d.list(recursive: true)) {
          if (e is File) {
            n++;
            b += await e.length();
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      dataDir = lokasi;
      jumlahFile = n;
      totalByte = b;
      memuat = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final induk = dataDir?.substring(0, dataDir!.length - '/Data'.length);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: C.bg2,
        surfaceTintColor: Colors.transparent,
        title: Text('Storage', style: kSub),
      ),
      body: Latar(
        child: memuat
            ? Center(child: CircularProgressIndicator(color: C.utama))
            : ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
                children: [
                  Pesan(
                    jumlahFile == 0
                        ? 'Belum ada file di folder Data.'
                        : '$jumlahFile file · ${_ukuran(totalByte)}. '
                              'Semuanya JSON biasa yang boleh disalin, '
                              'dipindah, atau dibaca di komputer.',
                  ),

                  _Path(
                    judul: 'Folder Data',
                    isi: dataDir ?? '-',
                    catatan:
                        'Rumah semua berkas di bawah.',
                  ),
                  jarakBlock,
                  _Path(
                    judul: 'State aplikasi',
                    isi: induk == null ? '-' : '$induk/state.json',
                    catatan:
                        'Pengaturan dan isi Catatan. Menghapus file ini '
                        'mengembalikan aplikasi ke isi bawaan.',
                  ),
                  jarakBlock,
                  _Path(
                    judul: 'Arsip lama',
                    isi: dataDir == null ? '-' : '$dataDir/Arsip-lama/',
                    catatan:
                        'Data lama yang disimpan: blok Catatan yang foldernya '
                        'hilang, hasil Reset di Settings, dan arsip dari '
                        'versi lama. '
                        'Aplikasi tidak pernah mengubahnya. Boleh kamu hapus '
                        'sendiri, atau lewat tombol Bersihkan file lama di '
                        'Settings.',
                  ),
                  const TautanFaq('arsip-lama', label: 'Apa isi arsip ini?'),
                  jarakBlock,
                  _Path(
                    judul: 'Blok Catatan',
                    isi: dataDir == null
                        ? '-'
                        : '$dataDir/Catatan/<nama blok>/',
                    catatan:
                        'Satu folder per blok, dinamai persis '
                        'seperti nama bloknya. Di dalamnya catatan.txt, '
                        'rekaman, dan foto, semuanya di satu tempat. Buka '
                        'folder yang kamu butuhkan lalu salin ke mana pun. '
                        'Menghapus atau memindahkan foldernya membuat blok '
                        'itu ikut hilang dari aplikasi, tetapi isinya '
                        'diarsipkan dulu.',
                  ),
                  const TautanFaq(
                    'catatan-folder-hilang',
                    label: 'Kalau foldernya dihapus?',
                  ),

                  jarakSeksi,
                  Text('Isi folder blok', style: kSub),
                  const SizedBox(height: 10),
                  Paper(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Data/Catatan/Kalkulus Lanjut/\n'
                          '  catatan.txt\n'
                          '  2026-08-23 09.05.07.m4a\n'
                          '  2026-08-23 09.41.22.jpg',
                          style: kLabel.copyWith(height: 1.7),
                        ),
                        const SizedBox(height: 10),
                        Container(height: 1, color: C.border),
                        const SizedBox(height: 10),
                        Text(
                          'Nama berkasnya cukup cap waktu, karena nama '
                          'block sudah jadi nama foldernya. catatan.txt berisi '
                          'judul lalu isinya, teks biasa yang bisa dibuka '
                          'editor apa pun.',
                          style: kRedup,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Media tidak masuk ke state.json. Yang tersimpan di '
                          'sana cuma jalur berkasnya.',
                          style: kIsi,
                        ),
                        const SizedBox(height: 8),
                        const TautanFaq(
                          'susunan-folder',
                          label: 'Kenapa dipisah?',
                        ),
                        const SizedBox(height: 10),
                        Container(height: 1, color: C.border),
                        const SizedBox(height: 10),
                        Text(
                          'Menyalin state.json saja tidak membawa suara '
                          'dan foto. Salin seluruh folder Data untuk cadangan '
                          'yang utuh.',
                          style: kLabel.copyWith(color: C.merah),
                        ),
                      ],
                    ),
                  ),

                  jarakSeksi,
                  Text('Cara mengambil filenya', style: kSub),
                  const SizedBox(height: 10),
                  Paper(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _langkah(
                          1,
                          'Sambungkan HP ke komputer dengan kabel, pilih mode '
                          'transfer file (MTP).',
                        ),
                        _langkah(
                          2,
                          'Buka path di atas lewat file manager komputer.',
                        ),
                        _langkah(
                          3,
                          'Salin seluruh folder Data. Itu sudah '
                          'cadangan utuh, termasuk rekaman dan foto.',
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Menghapus aplikasi ikut menghapus folder ini. '
                          'Salin dulu sebelum uninstall.',
                          style: kLabel,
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

  Widget _langkah(int n, String teks) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: C.utama.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '$n',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: C.utama,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(teks, style: kRedup)),
      ],
    ),
  );

  static String _ukuran(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / 1048576).toStringAsFixed(1)} MB';
  }
}

class _Path extends StatelessWidget {
  final String judul;
  final String isi;
  final String catatan;
  const _Path({required this.judul, required this.isi, required this.catatan});

  @override
  Widget build(BuildContext context) => Paper(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(judul, style: kBlockNama)),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: isi));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: const Text('Path disalin'),
                    backgroundColor: C.teks,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              behavior: HitTestBehavior.opaque,
              child: Icon(Icons.copy_rounded, size: 17, color: C.utama),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: C.teks.withValues(alpha: 0.045),
            borderRadius: BorderRadius.circular(8),
          ),
          child: SelectableText(
            isi,
            style: TextStyle(fontSize: 11.5, height: 1.5, color: C.teks),
          ),
        ),
        const SizedBox(height: 8),
        Text(catatan, style: kLabel),
      ],
    ),
  );
}
