package com.seekhunter.seek_hunter

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.CalendarContract
import io.flutter.plugin.common.MethodChannel
import android.os.Handler
import android.os.Looper
import java.util.Calendar

/**
 * নেটিভ ব্রিজ: Dart (MethodChannel "seek_hunter/native") ↔ Android ফিচার (§6.2)।
 * সব কল permission gate-এর পরেই আসে — এখানে শুধু চালানো হয়।
 */
object NativeBridge {
    const val CHANNEL = "seek_hunter/native"

    fun register(messenger: io.flutter.embedding.engine.FlutterEngine) {
        io.flutter.plugin.common.MethodChannel(
            messenger.dartExecutor.binaryMessenger, CHANNEL
        ).setMethodCallHandler { call, result ->
            runOnMain { handle(call, result) }
        }
    }

    private fun runOnMain(block: () -> Unit) {
        Handler(Looper.getMainLooper()).post(block)
    }

    private fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val ctx: Context = SeekHunterApp.instance
        try {
            when (call.method) {
                "notifications_read" -> {
                    val list = SeekHunterNotificationListener().readNotifications()
                    result.success(list)
                }
                "notification_reply" -> {
                    val ok = SeekHunterNotificationListener().reply(
                        call.argument<String>("key") ?: "",
                        call.argument<String>("message") ?: "")
                    result.success(ok)
                }
                "app_open" -> {
                    val a = SeekHunterAccessibilityService.instance
                    result.success(a?.openApp(call.argument<String>("package") ?: "")
                        ?: false)
                }
                "screen_read" -> {
                    val a = SeekHunterAccessibilityService.instance
                    result.success(a?.collectScreenText() ?: "(accessibility off)")
                }
                "screen_tap" -> result.success(
                    SeekHunterAccessibilityService.instance?.tap(
                        (call.argument<Number>("x") ?: 0f).toFloat(),
                        (call.argument<Number>("y") ?: 0f).toFloat()) ?: false)
                "screen_swipe" -> result.success(
                    SeekHunterAccessibilityService.instance?.swipe(
                        (call.argument<Number>("x1") ?: 0f).toFloat(),
                        (call.argument<Number>("y1") ?: 0f).toFloat(),
                        (call.argument<Number>("x2") ?: 0f).toFloat(),
                        (call.argument<Number>("y2") ?: 0f).toFloat()) ?: false)
                "screen_type" -> result.success(
                    SeekHunterAccessibilityService.instance?.typeText(
                        call.argument<String>("text") ?: "") ?: false)
                "screen_back" -> result.success(
                    SeekHunterAccessibilityService.instance?.goBack() ?: false)
                "screen_home" -> result.success(
                    SeekHunterAccessibilityService.instance?.goHome() ?: false)
                "alarm_set" -> {
                    val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    val atMillis = call.argument<Number>("atMillis")?.toLong()
                        ?: System.currentTimeMillis()
                    val intent = Intent(ctx, AlarmReceiver::class.java).apply {
                        putExtra("label", call.argument<String>("label") ?: "Seek Hunter")
                    }
                    val pi = PendingIntent.getBroadcast(
                        ctx, 0, intent,
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    am.setExactAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP, atMillis, pi)
                    result.success(true)
                }
                "calendar_create" -> {
                    val values = android.content.ContentValues().apply {
                        put(CalendarContract.Events.CALENDAR_ID, 1)
                        put(CalendarContract.Events.TITLE,
                            call.argument<String>("title") ?: "Seek Hunter")
                        put(CalendarContract.Events.DTSTART,
                            call.argument<Number>("startMillis")?.toLong()
                                ?: System.currentTimeMillis())
                        put(CalendarContract.Events.DTEND,
                            call.argument<Number>("endMillis")?.toLong()
                                ?: (System.currentTimeMillis() + 3_600_000))
                        put(CalendarContract.Events.EVENT_TIMEZONE,
                            java.util.TimeZone.getDefault().id)
                    }
                    val uri = ctx.contentResolver.insert(
                        CalendarContract.Events.CONTENT_URI, values)
                    result.success(uri?.lastPathSegment)
                }
                "sms_send" -> {
                    val sm = ctx.getSystemService(android.telephony.SmsManager::class.java)
                    sm?.sendTextMessage(
                        call.argument<String>("to"), null,
                        call.argument<String>("message"), null, null)
                    result.success(true)
                }
                "call_start" -> {
                    val intent = Intent(Intent.ACTION_CALL, Uri.parse(
                        "tel:${call.argument<String>("number")}"))
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    ctx.startActivity(intent)
                    result.success(true)
                }
                "pdf_extract_text" -> {
                    result.success(extractPdfText(
                        call.argument<String>("path") ?: "",
                        call.argument<Number>("maxChars")?.toInt() ?: 20000))
                }
                "sandbox_info" -> {
                    result.success(mapOf(
                        "filesDir" to ctx.filesDir.absolutePath,
                        "nativeLibDir" to ctx.applicationInfo.nativeLibraryDir
                    ))
                }
                "on_device_probe" -> {
                    result.success("ERROR: no native on-device engine is bundled in this build.")
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("NATIVE_ERROR", e.message, null)
        }
    }

    /** Upgrade 2: PDF থেকে পেজ-বাই-পেজ টেক্সট (pdfbox-android)। */
    private fun extractPdfText(path: String, maxChars: Int): String {
        return try {
            com.tom_roush.pdfbox.android.PDFBoxResourceLoader.init(SeekHunterApp.instance)
            val doc = com.tom_roush.pdfbox.pdmodel.PDDocument.load(java.io.File(path))
            try {
                val stripper = com.tom_roush.pdfbox.text.PDFTextStripper()
                val sb = StringBuilder()
                var page = 1
                while (page <= doc.numberOfPages && sb.length < maxChars) {
                    stripper.startPage = page
                    stripper.endPage = page
                    sb.append("----- Page $page -----\n")
                    sb.append(stripper.getText(doc).trim())
                    sb.append("\n")
                    page++
                }
                val out = sb.toString()
                if (out.length > maxChars) out.substring(0, maxChars) + "\n…[truncated]" else out
            } finally {
                doc.close()
            }
        } catch (e: Exception) {
            "ERROR: ${e.message}"
        }
    }
}

/** ছোট অ্যাপ্লিকেশন ক্লাস: context সব জায়গায় পাওয়ার জন্য। */
class SeekHunterApp : android.app.Application() {
    companion object {
        @Volatile lateinit var instance: Context
            private set
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }
}
