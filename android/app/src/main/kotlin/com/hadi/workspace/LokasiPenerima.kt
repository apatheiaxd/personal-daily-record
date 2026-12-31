package com.hadi.workspace

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Menyalakan lagi perekam sesudah HP dinyalakan ulang atau aplikasi
 *  diperbarui, dan meneruskan detak berkala ke layanannya. */
class LokasiPenerima : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (i.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                LokasiService.nyalakan(c, LokasiService.AKSI_MULAI)
            LokasiService.AKSI_DETAK ->
                LokasiService.nyalakan(c, LokasiService.AKSI_DETAK)
        }
    }
}
