import 'package:flutter/material.dart';

import 'chat.dart';
import 'evaluasi.dart';
import 'hari.dart';
import 'jurnal.dart';
import 'kalender.dart';
import 'linimasa.dart';
import 'rekaman.dart';
import 'umum.dart';

/// Buka tautan dalam bentuk alamat web ("rekaman/2026-12-30/55") di layar
/// asli yang sama artinya.
Future<void> bukaTautan(BuildContext c, String ke) async {
  final b = ke.replaceFirst('#', '').split('/');
  final a = b.length > 1 && b[1].isNotEmpty ? b[1] : null;
  final n = b.length > 2 ? int.tryParse(b[2]) : null;
  final tgl = a != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(a) ? a : null;
  final (String, Widget)? l = switch (b.first) {
    'rekaman' => (
      'Rekaman',
      tgl == null ? const RekamanLayar() : RekamanHariLayar(tgl, tuju: n),
    ),
    'jurnal' => ('Jurnal', JurnalLayar(tgl: tgl, tuju: n)),
    'evaluasi' => ('Evaluasi', EvaluasiLayar(tgl: tgl)),
    'hari' => ('Hari ini', HariLayar(tgl: tgl)),
    'kalender' || 'jadwal' => (
      'Kalender',
      KalenderLayar(tgl: tgl, sehari: b.length > 2 && b[2] == 'hari'),
    ),
    'linimasa' => ('Linimasa', LinimasaLayar(tgl: tgl)),
    'tugas' => ('Tugas', const TugasLayar()),
    'kebiasaan' => ('Kebiasaan', KebiasaanLayar(tgl: tgl)),
    'ringkasan' => ('Ringkasan', const RingkasanLayar()),
    'chat' => ('Chat', const ChatLayar()),
    _ => null,
  };
  if (l != null && c.mounted) await HalamanWeb.buka(c, l.$1, l.$2);
}
