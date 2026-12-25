import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/services/app_update_service.dart';
import '../domain/app_update_info.dart';

enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToInstall,
  permissionNeeded,
  error,
}

class AppUpdateState {
  const AppUpdateState({
    this.status = AppUpdateStatus.idle,
    this.installedVersion = '1.2.0',
    this.installedBuildNumber = '3',
    this.updateInfo,
    this.downloadProgress = 0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.downloadedApkPath,
    this.message,
    this.hasShownAutoDialog = false,
    this.hasDismissedBanner = false,
  });

  final AppUpdateStatus status;
  final String installedVersion;
  final String installedBuildNumber;
  final AppUpdateInfo? updateInfo;
  final double downloadProgress;
  final int downloadedBytes;
  final int totalBytes;
  final String? downloadedApkPath;
  final String? message;
  final bool hasShownAutoDialog;
  final bool hasDismissedBanner;

  bool get hasUpdate => updateInfo?.hasUpdate == true;
  bool get isDownloading => status == AppUpdateStatus.downloading;
  bool get isChecking => status == AppUpdateStatus.checking;

  String get formattedInstalledVersion =>
      'v$installedVersion (Build $installedBuildNumber)';

  AppUpdateState copyWith({
    AppUpdateStatus? status,
    String? installedVersion,
    String? installedBuildNumber,
    AppUpdateInfo? updateInfo,
    double? downloadProgress,
    int? downloadedBytes,
    int? totalBytes,
    String? downloadedApkPath,
    bool clearDownloadedApkPath = false,
    String? message,
    bool clearMessage = false,
    bool? hasShownAutoDialog,
    bool? hasDismissedBanner,
  }) {
    return AppUpdateState(
      status: status ?? this.status,
      installedVersion: installedVersion ?? this.installedVersion,
      installedBuildNumber: installedBuildNumber ?? this.installedBuildNumber,
      updateInfo: updateInfo ?? this.updateInfo,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedApkPath: clearDownloadedApkPath
          ? null
          : (downloadedApkPath ?? this.downloadedApkPath),
      message: clearMessage ? null : (message ?? this.message),
      hasShownAutoDialog: hasShownAutoDialog ?? this.hasShownAutoDialog,
      hasDismissedBanner: hasDismissedBanner ?? this.hasDismissedBanner,
    );
  }
}

/// Set to `false` in widget tests that don't want background network checks.
final autoCheckUpdatesProvider = Provider<bool>((ref) => true);

class UpdateController extends StateNotifier<AppUpdateState> {
  UpdateController(this._ref) : super(const AppUpdateState()) {
    _loadInstalledVersion();
  }

  final Ref _ref;
  CancelToken? _cancelToken;

  Future<void> _loadInstalledVersion() async {
    try {
      final info = await _ref
          .read(appUpdateServiceProvider)
          .getInstalledVersion();
      if (!mounted) return;
      state = state.copyWith(
        installedVersion: info.version,
        installedBuildNumber: info.buildNumber,
      );
    } catch (_) {
      // Keep default version fallback if platform channel unavailable (e.g. unit test)
    }
  }

  Future<AppUpdateInfo?> checkForUpdate({bool silent = false}) async {
    if (state.isChecking || state.isDownloading) return state.updateInfo;

    state = state.copyWith(
      status: AppUpdateStatus.checking,
      clearMessage: true,
    );

    try {
      final info = await _ref.read(appUpdateServiceProvider).checkForUpdate();
      if (!mounted) return info;

      if (info.hasUpdate) {
        state = state.copyWith(
          status: AppUpdateStatus.available,
          installedVersion: info.currentVersion,
          installedBuildNumber: info.currentBuildNumber,
          updateInfo: info,
          hasDismissedBanner: false,
          message:
              'Versi terbaru ${info.tagName} tersedia (${info.formattedApkSize}).',
        );
      } else {
        state = state.copyWith(
          status: AppUpdateStatus.upToDate,
          installedVersion: info.currentVersion,
          installedBuildNumber: info.currentBuildNumber,
          updateInfo: info,
          message:
              'Aplikasi sudah menggunakan versi terbaru (v${info.currentVersion}).',
        );
      }
      return info;
    } catch (e) {
      if (!mounted) return null;
      if (silent) {
        state = state.copyWith(
          status: AppUpdateStatus.idle,
          clearMessage: true,
        );
      } else {
        state = state.copyWith(
          status: AppUpdateStatus.error,
          message: 'Tidak dapat memeriksa pembaruan saat ini. Periksa koneksi internet Anda.',
        );
      }
      return null;
    }
  }

  void markAutoDialogShown() {
    if (!state.hasShownAutoDialog) {
      state = state.copyWith(hasShownAutoDialog: true);
    }
  }

  void dismissBanner() {
    state = state.copyWith(hasDismissedBanner: true);
  }

  Future<void> downloadAndInstall() async {
    final info = state.updateInfo;
    if (info == null || !info.hasDirectApk) {
      if (info != null) {
        await openReleaseInBrowser();
      }
      return;
    }

    // Reuse already downloaded APK if still present
    final cachedPath = state.downloadedApkPath;
    if (cachedPath != null && await File(cachedPath).exists()) {
      await _triggerInstall(cachedPath);
      return;
    }

    _cancelToken?.cancel();
    _cancelToken = CancelToken();

    state = state.copyWith(
      status: AppUpdateStatus.downloading,
      downloadProgress: 0,
      downloadedBytes: 0,
      totalBytes: info.apkSizeBytes,
      message: 'Mengunduh ${info.apkFileName ?? 'APK pembaruan'}...',
    );

    try {
      final path = await _ref
          .read(appUpdateServiceProvider)
          .downloadApk(
            updateInfo: info,
            cancelToken: _cancelToken,
            onProgress: (received, total) {
              if (!mounted) return;
              final progress = total > 0
                  ? (received / total).clamp(0.0, 1.0)
                  : 0.0;
              state = state.copyWith(
                downloadProgress: progress,
                downloadedBytes: received,
                totalBytes: total,
              );
            },
          );

      if (!mounted) return;
      state = state.copyWith(downloadedApkPath: path, downloadProgress: 1.0);

      await _triggerInstall(path);
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        state = state.copyWith(
          status: AppUpdateStatus.available,
          downloadProgress: 0,
          message: 'Unduhan pembaruan dibatalkan.',
        );
      } else {
        state = state.copyWith(
          status: AppUpdateStatus.error,
          message: 'Gagal mengunduh berkas APK. Anda tetap dapat mengunduh lewat browser.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        status: AppUpdateStatus.error,
        message: 'Gagal memproses pembaruan: $e',
      );
    }
  }

  Future<void> installDownloadedApk() async {
    final path = state.downloadedApkPath;
    if (path == null || !await File(path).exists()) {
      await downloadAndInstall();
      return;
    }
    await _triggerInstall(path);
  }

  Future<void> _triggerInstall(String filePath) async {
    final result = await _ref
        .read(appUpdateServiceProvider)
        .installApk(filePath);
    if (!mounted) return;

    switch (result) {
      case ApkInstallResult.launchedInstaller:
        state = state.copyWith(
          status: AppUpdateStatus.readyToInstall,
          message: 'Installer Android dibuka. Ketuk "Update / Perbarui" untuk memperbarui langsung tanpa uninstall.',
        );
      case ApkInstallResult.permissionRequested:
        state = state.copyWith(
          status: AppUpdateStatus.permissionNeeded,
          message: 'Aktifkan izin "Izinkan dari sumber ini" pada pengaturan Android yang terbuka, lalu kembali dan ketuk "Pasang Sekarang".',
        );
      case ApkInstallResult.unsupportedPlatform:
        state = state.copyWith(
          status: AppUpdateStatus.available,
          message: 'Instalasi otomatis hanya tersedia di perangkat Android. Gunakan tombol "Buka di Browser".',
        );
    }
  }

  void cancelDownload() {
    _cancelToken?.cancel('Dibatalkan pengguna');
    _cancelToken = null;
  }

  Future<void> openReleaseInBrowser() async {
    final url =
        state.updateInfo?.apkDownloadUrl ??
        state.updateInfo?.releasePageUrl ??
        'https://github.com/reeennnooo/ApartRent-Management/releases';
    await _ref.read(appUpdateServiceProvider).openReleasePageInBrowser(url);
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }
}

final updateControllerProvider =
    StateNotifierProvider<UpdateController, AppUpdateState>(
      (ref) => UpdateController(ref),
    );
