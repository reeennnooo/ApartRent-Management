class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.latestVersion,
    required this.tagName,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.releasePageUrl,
    required this.hasUpdate,
    this.apkDownloadUrl,
    this.apkFileName,
    this.apkSizeBytes = 0,
    this.publishedAt,
  });

  final String currentVersion;
  final String currentBuildNumber;
  final String latestVersion;
  final String tagName;
  final String releaseTitle;
  final String releaseNotes;
  final String releasePageUrl;
  final bool hasUpdate;
  final String? apkDownloadUrl;
  final String? apkFileName;
  final int apkSizeBytes;
  final DateTime? publishedAt;

  bool get hasDirectApk =>
      apkDownloadUrl != null && apkDownloadUrl!.trim().isNotEmpty;

  String get formattedApkSize {
    if (apkSizeBytes <= 0) return '-';
    final mb = apkSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class SemverComparator {
  SemverComparator._();

  /// Normalizes strings like `"v1.2.0"`, `"1.2.0+3"`, or `"V2.1"` into `[major, minor, patch]`.
  static List<int> parseCoreParts(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    // Strip build metadata (+12) and pre-release (-beta.1)
    cleaned = cleaned.split('+').first.split('-').first;
    final segments = cleaned.split('.');
    return List<int>.generate(3, (index) {
      if (index >= segments.length) return 0;
      return int.tryParse(segments[index].replaceAll(RegExp(r'[^0-9]'), '')) ??
          0;
    });
  }

  /// Extracts optional `+buildNumber` suffix if present, otherwise returns null.
  static int? parseBuildMetadata(String raw) {
    final plusParts = raw.trim().split('+');
    if (plusParts.length < 2) return null;
    return int.tryParse(plusParts[1].replaceAll(RegExp(r'[^0-9]'), ''));
  }

  /// Returns `true` if [latest] is strictly newer than [current].
  static bool isNewerVersion({
    required String latest,
    required String current,
    String? currentBuildNumber,
  }) {
    final latestParts = parseCoreParts(latest);
    final currentParts = parseCoreParts(current);

    for (var i = 0; i < 3; i++) {
      if (latestParts[i] != currentParts[i]) {
        return latestParts[i] > currentParts[i];
      }
    }

    final latestBuild = parseBuildMetadata(latest);
    final curBuild =
        int.tryParse((currentBuildNumber ?? '').trim()) ??
        parseBuildMetadata(current);
    if (latestBuild != null && curBuild != null) {
      return latestBuild > curBuild;
    }

    return false;
  }

  static String stripPrefix(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      return trimmed.substring(1);
    }
    return trimmed;
  }
}
