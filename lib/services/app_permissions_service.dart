import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_notification_service.dart';

/// Meminta izin runtime utama (kamera dan notifikasi) satu kali setelah
/// pengguna berhasil masuk pada instalasi baru.
///
/// Permintaan dijalankan berurutan karena sistem operasi hanya dapat
/// menampilkan satu dialog izin dalam satu waktu. Jika pengguna menolak,
/// aplikasi tidak memaksa ulang pada startup berikutnya.
class AppPermissionsService {
  static const String requestedKey = 'aturaja_initial_permissions_requested';

  final SharedPreferences? preferences;
  final AppNotificationService? notifications;
  @visibleForTesting
  final Future<void> Function()? requestCameraOverride;
  @visibleForTesting
  final Future<void> Function()? requestNotificationOverride;
  @visibleForTesting
  final bool? isSupportedPlatformOverride;

  bool _inFlight = false;

  AppPermissionsService({
    this.preferences,
    this.notifications,
    this.requestCameraOverride,
    this.requestNotificationOverride,
    this.isSupportedPlatformOverride,
  });

  bool get _isSupportedPlatform {
    if (isSupportedPlatformOverride != null) {
      return isSupportedPlatformOverride!;
    }
    if (kIsWeb) {
      return false;
    }
    return Platform.isAndroid || Platform.isIOS;
  }

  /// Menjalankan permintaan izin awal jika belum pernah diminta sebelumnya.
  /// Mengembalikan `true` jika permintaan dijalankan pada pemanggilan ini.
  Future<bool> requestInitialPermissionsIfNeeded() async {
    if (_inFlight || !_isSupportedPlatform) {
      return false;
    }
    final SharedPreferences? prefs = preferences;
    if (prefs == null) {
      return false;
    }
    if (prefs.getBool(requestedKey) == true) {
      return false;
    }

    _inFlight = true;
    // Tandai segera agar lifecycle/rebuild saat dialog izin terbuka tidak
    // memicu permintaan ganda.
    await prefs.setBool(requestedKey, true);
    try {
      await _requestCamera();
      await _requestNotification();
      return true;
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _requestCamera() async {
    if (requestCameraOverride != null) {
      await requestCameraOverride!();
      return;
    }
    try {
      final PermissionStatus status = await Permission.camera.status;
      if (!status.isGranted && !status.isPermanentlyDenied) {
        await Permission.camera.request();
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Gagal meminta izin kamera awal: $error');
      }
    }
  }

  Future<void> _requestNotification() async {
    if (requestNotificationOverride != null) {
      await requestNotificationOverride!();
      return;
    }
    try {
      final AppNotificationService? service = notifications;
      if (service != null) {
        await service.requestPermissions();
        return;
      }
      final PermissionStatus status = await Permission.notification.status;
      if (!status.isGranted && !status.isPermanentlyDenied) {
        await Permission.notification.request();
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Gagal meminta izin notifikasi awal: $error');
      }
    }
  }
}
