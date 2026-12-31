import 'package:flutter/material.dart';

import '../berkas.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';

/// Layar yang muncul saat DOKUMEN dibagikan ke aplikasi ini — PDF, DOCX, PPT.
///
/// Tugasnya cuma satu: menanyakan berkas ini masuk ke blok mana.
///
/// Tak ada tebak-tebakan seperti di layar impor JSON, dan itu disengaja. Nama
/// berkas dari dosen ("Materi 3.pdf", "TUGAS.docx") hampir tak pernah memuat
/// nama mata kuliahnya, jadi menebak dari situ akan salah lebih sering
/// daripada benar — dan berkas yang mendarat di blok keliru baru ketahuan
/// berminggu-minggu kemudian, saat dicari dan tak ada.
///
/// Isinya sendiri TIDAK pernah dibaca. Aplikasi ini tak punya urusan dengan
/// apa yang ada di dalam PDF; ia cuma menaruhnya di folder yang tepat.
class SimpanDokumenScreen extends StatefulWidget {
  final AppState state;

  /// Nama & ukuran dokumen yang sedang menunggu.
  final String nama;
  final int ukuran;

  final VoidCallback? onSelesai;

  const SimpanDokumenScreen({
    super.key,
    required this.state,
    required this.nama,
    required this.ukuran,
    this.onSelesai,
  });

  @override
  State<SimpanDokumenScreen> createState() => _SimpanDokumenScreenState();
}

class _SimpanDokumenScreenState extends State<SimpanDokumenScreen> {
  String? pilih;
  bool sibuk = false;
  String? pesan;

  /// Blok yang paling belakangan disentuh ada di atas — dokumen dari dosen
  /// hampir selalu untuk mata kuliah yang barusan berjalan.
  List<Catatan> get _urut {
    final l = [...widget.state.catatan];
    l.sort((a, b) => b.ubahAt.compareTo(a.ubahAt));
    return l;
  }

  Future<void> _simpan() async {
    var c = widget.state.catatan.where((e) => e.id == pilih).firstOrNull;
    setState(() {
      sibuk = true;
      pesan = null;
    });
    try {
      // Blok baru dinamai dari berkasnya tanpa ekstensi — tebakan yang jelas
      // salahnya dan gampang diganti, lebih baik daripada "Blok 7" yang tak
      // memberi petunjuk apa pun tentang isinya.
      //
      // DIBUAT dulu, tapi belum dimasukkan ke daftar: kalau penyalinan gagal,
      // blok kosong itu akan tertinggal sebagai sampah yang tak pernah diminta
      // siapa pun — dan karena namanya mirip berkas, ia terbaca seolah
      // berhasil.
      final baru = c == null;
      if (c == null) {
        final titik = widget.nama.lastIndexOf('.');
        final judul =
            titik > 0 ? widget.nama.substring(0, titik) : widget.nama;
        // Nama yang sudah dipakai diberi akhiran: dua blok senama berbagi
        // satu folder.
        c = Catatan(judul: Store.namaBlokUnik(widget.state, judul));
      }

      final folder = await Store.folderCatatan(c.tajuk);
      final hasil = await BerkasMasuk.simpanKe(folder);
      // Sampai di sini berarti berkasnya BENAR-BENAR sudah pindah.
      if (baru) widget.state.catatan.add(c);
      c.lampiran.add(Lampiran(
        nama: hasil.nama,
        berkas: hasil.jalur,
        ukuran: hasil.ukuran,
      ));
      c.ubahAt = DateTime.now().millisecondsSinceEpoch;

      await Store.save(widget.state);
      await Store.tulisCatatanTxt(c);
      widget.onSelesai?.call();
      if (!mounted) return;
      final nama = c.tajuk;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${hasil.nama} disimpan ke $nama.')),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          sibuk = false;
          pesan = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final daftar = _urut;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: C.bg2,
        surfaceTintColor: Colors.transparent,
        title: Text('Simpan ke Catatan', style: kSub),
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: C.teks),
          // Membatalkan ikut MEMBUANG salinan di cache. Kalau tidak, dokumen
          // itu ditawarkan lagi tiap kali aplikasi kembali ke depan.
          onPressed: () async {
            await BerkasMasuk.buang();
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ),
      body: LatarLayar(
        sendiri: true,
        // Tombolnya dipaku di bawah — daftar bloknya bisa panjang, dan
        // tindakan utama yang harus dicari dengan menggulir terbaca sebagai
        // layar yang belum selesai (pelajaran dari bug 16.10).
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                children: [
                  if (pesan != null) Pesan(pesan!, warna: C.merah),
                  Paper(
                    angkat: Angkat.rendah,
                    child: Row(
                      children: [
                        Icon(_ikon(widget.nama), size: 26, color: C.biru),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.nama,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: kBlockNama),
                              const SizedBox(height: 2),
                              Text(BerkasMasuk.ukuranTeks(widget.ukuran),
                                  style: kLabel),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Berkasnya disimpan apa adanya di folder blok yang kamu '
                    'pilih. Isinya tidak dibaca sama sekali.',
                    style: kLabel,
                  ),
                  jarakSeksi,
                  Seksi('Simpan ke blok'),
                  for (final c in daftar) _baris(c),
                  _barisBaru(),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              decoration: BoxDecoration(
                color: C.bg,
                border: Border(top: BorderSide(color: C.border, width: 1)),
              ),
              child: SafeArea(
                top: false,
                child: Tombol(
                  'Simpan',
                  utama: true,
                  sibuk: sibuk,
                  onTap: _simpan,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _baris(Catatan c) {
    final aktif = pilih == c.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => setState(() => pilih = c.id),
        behavior: HitTestBehavior.opaque,
        child: Paper(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          angkat: aktif ? Angkat.sedang : Angkat.rendah,
          pita: aktif ? C.utama : null,
          child: Row(
            children: [
              Icon(
                aktif
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 19,
                color: aktif ? C.utama : C.samar,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.tajuk,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kBlockNama),
                    if (c.lampiran.isNotEmpty ||
                        c.rekaman.isNotEmpty ||
                        c.foto.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(_isi(c), style: kLabel),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _isi(Catatan c) {
    final b = <String>[];
    if (c.rekaman.isNotEmpty) b.add('${c.rekaman.length} rekaman');
    if (c.foto.isNotEmpty) b.add('${c.foto.length} foto');
    if (c.lampiran.isNotEmpty) b.add('${c.lampiran.length} berkas');
    return b.join(' · ');
  }

  Widget _barisBaru() {
    final aktif = pilih == null;
    return GestureDetector(
      onTap: () => setState(() => pilih = null),
      behavior: HitTestBehavior.opaque,
      child: Paper(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        angkat: aktif ? Angkat.sedang : Angkat.rendah,
        pita: aktif ? C.utama : null,
        child: Row(
          children: [
            Icon(
              aktif
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 19,
              color: aktif ? C.utama : C.samar,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Blok baru', style: kBlockNama),
                  const SizedBox(height: 2),
                  Text('Dinamai dari berkasnya, bisa diganti kapan saja',
                      style: kLabel),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _ikon(String nama) {
    final n = nama.toLowerCase();
    if (n.endsWith('.pdf')) return Icons.picture_as_pdf_rounded;
    if (n.endsWith('.ppt') || n.endsWith('.pptx')) return Icons.slideshow_rounded;
    if (n.endsWith('.xls') || n.endsWith('.xlsx')) return Icons.table_chart_rounded;
    return Icons.description_rounded;
  }
}

extension _First<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
