import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/update/domain/app_update_info.dart';
import '../constants/app_constants.dart';
import '../network/api_client.dart';

enum ApkInstallResult {
  launchedInstaller,
  permissionRequested,
  unsupportedPlatform,
}

typedef InstalledVersionLoader =
    Future<({String version, String buildNumber})> Function();

/// Checks GitHub Releases for newer APK versions, downloads the APK with live
/// progress, and triggers the native Android Package Installer via FileProvider
/// so users can upgrade in-place without uninstalling.
class AppUpdateService {
  AppUpdateService(
    this._apiClient, {
    Dio? downloadDio,
    InstalledVersionLoader? versionLoader,
    MethodChannel? methodChannel,
  }) : _downloadDio =
           downloadDio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 20),
               receiveTimeout: const Duration(minutes: 5),
               followRedirects: true,
               headers: const {'User-Agent': 'ApartRent-Management-Android'},
             ),
           ),
       _versionLoader = versionLoader ?? _defaultVersionLoader,
       _channel =
           methodChannel ??
           const MethodChannel('com.apartrent.management/app_updater');

  final ApiClient _apiClient;
  final Dio _downloadDio;
  final InstalledVersionLoader _versionLoader;
  final MethodChannel _channel;

  static Future<({String version, String buildNumber})>
  _defaultVersionLoader() async {
    final info = await PackageInfo.fromPlatform();
    return (version: info.version, buildNumber: info.buildNumber);
  }

  Future<({String version, String buildNumber})> getInstalledVersion() =>
      _versionLoader();

  Future<AppUpdateInfo> checkForUpdate({
    String apiUrl = AppConstants.githubReleasesLatestApiUrl,
  }) async {
    final installed = await _versionLoader();
    final response = await _apiClient.getJson(
      apiUrl,
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'ApartRent-Management-Android',
      },
    );

    final tagName = (response['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) {
      throw const ApiException(
        message: 'Informasi rilis terbaru belum tersedia di GitHub.',
      );
    }

    final latestVersion = SemverComparator.stripPrefix(tagName);
    final releaseTitle =
        (response['name'] as String?)?.trim().isNotEmpty == true
        ? (response['name'] as String).trim()
        : 'ApartRent Management $tagName';
    final releaseNotes = (response['body'] as String?)?.trim() ?? '';
    final releasePageUrl =
        (response['html_url'] as String?)?.trim().isNotEmpty == true
        ? (response['html_url'] as String).trim()
        : AppConstants.githubReleasesPageUrl;
    final publishedAt = response['published_at'] != null
        ? DateTime.tryParse(response['published_at'].toString())
        : null;

    String? apkUrl;
    String? apkName;
    var apkSize = 0;

    final assets = response['assets'];
    if (assets is List) {
      for (final item in assets) {
        if (item is Map) {
          final name = (item['name'] ?? '').toString();
          final downloadUrl = (item['browser_download_url'] ?? '').toString();
          if (name.toLowerCase().endsWith('.apk') && downloadUrl.isNotEmpty) {
            apkName = name;
            apkUrl = downloadUrl;
            apkSize = ((item['size'] as num?) ?? 0).toInt();
            break;
          }
        }
      }
    }

    final hasUpdate = SemverComparator.isNewerVersion(
      latest: latestVersion,
      current: installed.version,
      currentBuildNumber: installed.buildNumber,
    );

    return AppUpdateInfo(
      currentVersion: installed.version,
      currentBuildNumber: installed.buildNumber,
      latestVersion: latestVersion,
      tagName: tagName,
      releaseTitle: releaseTitle,
      releaseNotes: releaseNotes,
      releasePageUrl: releasePageUrl,
      hasUpdate: hasUpdate,
      apkDownloadUrl: apkUrl,
      apkFileName: apkName,
      apkSizeBytes: apkSize,
      publishedAt: publishedAt,
    );
  }

  /// Downloads the release APK into `<cache>/updates/` and returns the local file path.
  Future<String> downloadApk({
    required AppUpdateInfo updateInfo,
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final downloadUrl = updateInfo.apkDownloadUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      throw const ApiException(
        message: 'Berkas APK tidak ditemukan pada rilis GitHub terbaru.',
      );
    }

    final cacheDir = await getTemporaryDirectory();
    final updatesDir = Directory(p.join(cacheDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    // Clean stale APKs so storage stays tidy
    await for (final entity in updatesDir.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
        try {
          await entity.delete();
        } catch (_) {
          // Ignore cleanup errors
        }
      }
    }

    final safeFileName = (updateInfo.apkFileName ?? 'ApartRent-Update.apk')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final targetPath = p.join(updatesDir.path, safeFileName);

    await _downloadDio.download(
      downloadUrl,
      targetPath,
      cancelToken: cancelToken,
      deleteOnError: true,
      onReceiveProgress: (received, total) {
        final effectiveTotal = total > 0 ? total : updateInfo.apkSizeBytes;
        onProgress(received, effectiveTotal);
      },
    );

    final file = File(targetPath);
    if (!await file.exists() || await file.length() == 0) {
      throw const ApiException(
        message: 'Berkas APK hasil unduhan kosong atau tidak lengkap.',
      );
    }

    return targetPath;
  }

  Future<bool> canRequestPackageInstalls() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final allowed = await _channel.invokeMethod<bool>(
      'canRequestPackageInstalls',
    );
    return allowed ?? false;
  }

  Future<void> openUnknownSourcesSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openUnknownSourcesSettings');
  }

  /// Launches the native Android Package Installer via FileProvider.
  /// If "Install unknown apps" permission is not yet granted on Android 8+,
  /// redirects user directly to the permission screen.
  Future<ApkInstallResult> installApk(String filePath) async {
    if (kIsWeb || !Platform.isAndroid) {
      return ApkInstallResult.unsupportedPlatform;
    }

    final status = await _channel.invokeMethod<String>('installApk', {
      'filePath': filePath,
    });

    return switch (status) {
      'launched' => ApkInstallResult.launchedInstaller,
      'permission_requested' => ApkInstallResult.permissionRequested,
      _ => ApkInstallResult.unsupportedPlatform,
    };
  }

  Future<bool> openReleasePageInBrowser(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
