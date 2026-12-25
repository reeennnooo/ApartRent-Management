package com.apartrent.management

import androidx.core.content.FileProvider

/**
 * Dedicated FileProvider subclass for in-app APK updates so it never conflicts
 * with FileProvider declarations from third-party Flutter plugins.
 */
class AppUpdateFileProvider : FileProvider()
