package com.jiaqifeng.hacki

import io.flutter.plugin.common.BinaryMessenger
import java.io.Closeable

/** F-Droid ships without ML Kit, so there is no translation channel to register. */
internal fun BinaryMessenger.registerCommentTranslation(): Closeable? = null
