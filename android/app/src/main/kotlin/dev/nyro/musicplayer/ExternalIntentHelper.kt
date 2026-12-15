package dev.nyro.musicplayer

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodChannel

object ExternalIntentHelper {
    fun openExternalUrl(
        appContext: Context,
        activity: Activity?,
        urlString: String?,
    ): Boolean {
        val trimmed = urlString?.trim()
        if (trimmed.isNullOrEmpty()) return false
        return try {
            val uri = Uri.parse(trimmed)
            val intent = when (uri.scheme?.lowercase()) {
                "https", "http" -> Intent(Intent.ACTION_VIEW, uri).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE)
                }
                "mailto" -> Intent(Intent.ACTION_SENDTO, uri)
                else -> return false
            }
            startActivity(appContext, activity, intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun shareAudioTrack(
        appContext: Context,
        activity: Activity?,
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        try {
            val uri = Uri.parse(contentUriString)
            val resolvedMime = mimeType?.takeIf { it.isNotBlank() }
                ?: appContext.contentResolver.getType(uri)
                ?: "audio/*"

            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = resolvedMime
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!title.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, title)
                    putExtra(Intent.EXTRA_TITLE, title)
                }
                clipData = ClipData.newRawUri(title ?: "Audio", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }

            val chooser = Intent.createChooser(shareIntent, "Share audio").apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }

            startActivity(appContext, activity, chooser)
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_ERROR", e.message ?: "Unable to share audio file.", null)
        }
    }

    private fun startActivity(appContext: Context, activity: Activity?, intent: Intent) {
        if (activity != null) {
            activity.startActivity(intent)
        } else {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
        }
    }
}
