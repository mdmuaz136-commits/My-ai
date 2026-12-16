package com.seekhunter.seek_hunter

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.CalendarContract
import android.provider.ContactsContract
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

/**
 * নেটিভ ব্রিজ: Dart (MethodChannel "seek_hunter/native") ↔ Android ফিচার (§6.2)।
 * সব কল permission gate-এর পরেই আসে — এখানে শুধু চালানো হয়।
 */
object NativeBridge {
    const val CHANNEL = "seek_hunter/native"

    /** Runtime permission popups-এর জন্য আসল Activity (MainActivity সেট করে)। */
    @Volatile
    var activity: android.app.Activity? = null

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
                "screen_tap" -> {
                    val ok = SeekHunterAccessibilityService.instance?.tap(
                        (call.argument<Number>("x") ?: 0f).toFloat(),
                        (call.argument<Number>("y") ?: 0f).toFloat()) ?: false
                    resultAfterDelay(result, ok, 500)
                }
                "screen_swipe" -> {
                    val ok = SeekHunterAccessibilityService.instance?.swipe(
                        (call.argument<Number>("x1") ?: 0f).toFloat(),
                        (call.argument<Number>("y1") ?: 0f).toFloat(),
                        (call.argument<Number>("x2") ?: 0f).toFloat(),
                        (call.argument<Number>("y2") ?: 0f).toFloat()) ?: false
                    resultAfterDelay(result, ok, 550)
                }
                "screen_type" -> {
                    val ok = SeekHunterAccessibilityService.instance?.typeText(
                        call.argument<String>("text") ?: "") ?: false
                    // UI settle delay — multi-step screen task-এ পরের action আগে
                    // পাঠালে স্ক্রিন আপডেট হওয়ার আগেই ট্যাপ হয়ে যায়।
                    resultAfterDelay(result, if (ok) true else false, 500)
                }
                "screen_back" -> {
                    val ok = SeekHunterAccessibilityService.instance?.goBack() ?: false
                    resultAfterDelay(result, ok, 450)
                }
                "screen_home" -> {
                    val ok = SeekHunterAccessibilityService.instance?.goHome() ?: false
                    resultAfterDelay(result, ok, 450)
                }
                "permissions_status" -> result.success(permissionsStatus())
                "request_permissions" -> requestPermissions(
                    call.argument<List<String>>("permissions") ?: emptyList(), result)
                "contacts_search" -> result.success(contactsSearch(
                    call.argument<String>("query") ?: ""))
                "open_accessibility_settings" -> {
                    ctx.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "open_notification_listener_settings" -> {
                    ctx.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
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
                "open_file" -> {
                    result.success(openGeneratedFile(
                        call.argument<String>("path") ?: ""))
                }
                "save_image_to_gallery" -> {
                    result.success(saveImageToGallery(
                        call.argument<String>("path") ?: ""))
                }
                "tts_speak" -> {
                    ttsSpeak(
                        call.argument<String>("text") ?: "",
                        call.argument<String>("lang") ?: "en-US",
                        (call.argument<Double>("speed") ?: 1.0).toFloat(),
                        result)
                }
                "tts_stop" -> {
                    result.success(ttsStop())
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

    /** UI settle delay-এর পরে result পাঠানো। */
    private fun resultAfterDelay(result: MethodChannel.Result, value: Any, delayMs: Long) {
        Handler(Looper.getMainLooper()).postDelayed({ result.success(value) }, delayMs)
    }

    /** তৈরি করা ফাইল সিস্টেম অ্যাপে (viewer) খোলা — FileProvider URI দিয়ে। */
    private fun openGeneratedFile(path: String): Boolean {
        val f = java.io.File(path)
        if (!f.exists()) return false
        return try {
            val uri = androidx.core.content.FileProvider.getUriForFile(
                SeekHunterApp.instance,
                SeekHunterApp.instance.packageName + ".fileprovider", f)
            val ext = f.extension.lowercase()
            val mime = android.webkit.MimeTypeMap.getSingleton()
                .getMimeTypeFromExtension(ext) ?: "application/octet-stream"
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, mime)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK)
            SeekHunterApp.instance.startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Image Studio: ছবিটা MediaStore (phone gallery) তে সেভ করা — API 29+ সেফ। */
    private fun saveImageToGallery(path: String): Boolean {
        val f = java.io.File(path)
        if (!f.exists()) return false
        return try {
            val ctx = SeekHunterApp.instance
            val name = "SeekHunter_${System.currentTimeMillis()}.png"
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
                val values = android.content.ContentValues().apply {
                    put(android.provider.MediaStore.Images.Media.DISPLAY_NAME, name)
                    put(android.provider.MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(android.provider.MediaStore.Images.Media.RELATIVE_PATH,
                        android.os.Environment.DIRECTORY_PICTURES + "/SeekHunter")
                    put(android.provider.MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = ctx.contentResolver.insert(
                    android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return false
                ctx.contentResolver.openOutputStream(uri)?.use { out ->
                    f.inputStream().use { it.copyTo(out) }
                }
                values.clear()
                values.put(android.provider.MediaStore.Images.Media.IS_PENDING, 0)
                ctx.contentResolver.update(uri, values, null, null)
            } else {
                val dir = android.os.Environment.getExternalStoragePublicDirectory(
                    android.os.Environment.DIRECTORY_PICTURES + "/SeekHunter")
                if (!dir.exists()) dir.mkdirs()
                f.copyTo(java.io.File(dir, name), overwrite = true)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    // ---- ফোন পারমিশন (আসল Android runtime popups) ----

    private val permissionResultPending = mutableListOf<MethodChannel.Result>()

    /** Dart-এ যে নামে পাঠানো হয় সেই নামেই আসল Android permission-এ ম্যাপ। */
    private fun resolvePermission(name: String): String = when (name) {
        "CALL_PHONE" -> android.Manifest.permission.CALL_PHONE
        "READ_CONTACTS" -> android.Manifest.permission.READ_CONTACTS
        "SEND_SMS" -> android.Manifest.permission.SEND_SMS
        "READ_SMS" -> android.Manifest.permission.READ_SMS
        "READ_CALENDAR" -> android.Manifest.permission.READ_CALENDAR
        "WRITE_CALENDAR" -> android.Manifest.permission.WRITE_CALENDAR
        "RECORD_AUDIO" -> android.Manifest.permission.RECORD_AUDIO
        "POST_NOTIFICATIONS" -> "android.permission.POST_NOTIFICATIONS"
        else -> "android.permission.$name"
    }

    private fun permissionsStatus(): Map<String, Boolean> {
        val ctx = SeekHunterApp.instance
        val names = listOf(
            "CALL_PHONE", "READ_CONTACTS", "SEND_SMS", "READ_SMS",
            "READ_CALENDAR", "WRITE_CALENDAR", "RECORD_AUDIO", "POST_NOTIFICATIONS")
        return names.associateWith { n ->
            ContextCompat.checkSelfPermission(
                ctx, resolvePermission(n)) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestPermissions(names: List<String>, result: MethodChannel.Result) {
        val act = activity
        if (act == null || act.isFinishing) {
            result.success(permissionsStatus())
            return
        }
        val toRequest = names.map { resolvePermission(it) }.filter {
            ContextCompat.checkSelfPermission(act, it) != PackageManager.PERMISSION_GRANTED
        }
        if (toRequest.isEmpty()) {
            result.success(permissionsStatus())
            return
        }
        permissionResultPending.add(result)
        ActivityCompat.requestPermissions(act, toRequest.toTypedArray(), 4242)
    }

    /** MainActivity.onRequestPermissionsResult থেকে ডাকা হয়। */
    fun onPermissionResult() {
        val status = permissionsStatus()
        while (permissionResultPending.isNotEmpty()) {
            val r = permissionResultPending.removeAt(0)
            runOnMain { r.success(status) }
        }
    }

    /** ContactsContract দিয়ে নাম/নম্বর খোঁজা — "Call Abbu"-র জন্য। */
    private fun contactsSearch(query: String): List<Map<String, String>> {
        if (query.isBlank()) return emptyList()
        val ctx = SeekHunterApp.instance
        if (ContextCompat.checkSelfPermission(
                ctx, android.Manifest.permission.READ_CONTACTS)
            != PackageManager.PERMISSION_GRANTED) {
            return listOf(mapOf("error" to "READ_CONTACTS permission not granted"))
        }
        val out = LinkedHashMap<String, Map<String, String>>()
        val uri = ContactsContract.CommonDataKinds.Phone.CONTENT_URI
        val where = "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?"
        try {
            var cursor: Cursor? = null
            try {
                cursor = ctx.contentResolver.query(
                    uri, arrayOf(
                        ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                        ContactsContract.CommonDataKinds.Phone.NUMBER),
                    where, arrayOf("%$query%"), null)
                while (cursor?.moveToNext() == true && out.size < 10) {
                    val name = cursor.getString(0) ?: continue
                    val number = cursor.getString(1) ?: continue
                    if (!out.containsKey(name)) {
                        out[name] = mapOf("name" to name, "number" to number)
                    }
                }
            } finally {
                cursor?.close()
            }
        } catch (e: Exception) {
            return listOf(mapOf("error" to (e.message ?: "contacts query failed")))
        }
        return out.values.toList()
    }

    // ---- Read-Aloud (Tool 6): Android TextToSpeech, bn-BD/en-US auto switch ----

    private var tts: android.speech.tts.TextToSpeech? = null

    @Volatile
    private var ttsReady = false

    @Volatile
    private var ttsPendingResult: MethodChannel.Result? = null

    private fun completeTts(ok: Boolean) {
        ttsPendingResult?.success(ok)
        ttsPendingResult = null
    }

    private fun ttsSpeak(
        text: String,
        lang: String,
        speed: Float,
        result: MethodChannel.Result
    ) {
        if (!ttsReady) {
            if (tts == null) {
                tts = android.speech.tts.TextToSpeech(
                    SeekHunterApp.instance
                ) { status ->
                    ttsReady = status == android.speech.tts.TextToSpeech.SUCCESS
                    if (ttsReady) startSpeak(text, lang, speed, result)
                    else result.success(false)
                }
            } else {
                result.success(false)
            }
            return
        }
        startSpeak(text, lang, speed, result)
    }

    private fun startSpeak(
        text: String,
        lang: String,
        speed: Float,
        result: MethodChannel.Result
    ) {
        val engine = tts ?: return result.success(false)
        try {
            val locale = if (lang.startsWith("bn")) java.util.Locale("bn", "BD")
            else java.util.Locale.US
            val res = engine.setLanguage(locale)
            if (res == android.speech.tts.TextToSpeech.LANG_MISSING_DATA ||
                res == android.speech.tts.TextToSpeech.LANG_NOT_SUPPORTED) {
                engine.setLanguage(java.util.Locale.US)
            }
            engine.setSpeechRate(speed)
            engine.setOnUtteranceProgressListener(
                object : android.speech.tts.UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}
                    override fun onDone(utteranceId: String?) = completeTts(true)
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) = completeTts(false)
                })
            // Result রেখে দিই — onDone/onError-এ সম্পূর্ণ হবে (নন-ব্লকিং)।
            ttsPendingResult = result
            val spoken = engine.speak(
                text, android.speech.tts.TextToSpeech.QUEUE_FLUSH,
                android.os.Bundle.EMPTY, "seek_tts")
            if (spoken < 0) completeTts(false)
        } catch (e: Exception) {
            completeTts(false)
        }
    }

    private fun ttsStop(): Boolean {
        return try {
            tts?.stop()
            completeTts(true)
            true
        } catch (e: Exception) {
            false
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
