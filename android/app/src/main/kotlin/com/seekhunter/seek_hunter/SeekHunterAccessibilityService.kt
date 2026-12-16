package com.seekhunter.seek_hunter

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * AccessibilityService — স্ক্রিন পড়া ও ট্যাপ/সোয়াইপ/টাইপ (§6.2)।
 * ব্যবহারকারী সেটিংস থেকে সেবাটি চালু করবে; শুধু তখনই কাজ করে।
 */
class SeekHunterAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile var instance: SeekHunterAccessibilityService? = null
            private set

        var lastScreenText: String = ""
    }

    override fun onServiceConnected() {
        instance = this
        serviceInfo = serviceInfo.apply {
            eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED or
                    AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
            feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
            flags = AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
        }
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // স্ক্রিন টেক্সট হালকা রাখতে শুধু window state change-এ পড়ি।
        if (event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            lastScreenText = collectScreenText()
        }
    }

    override fun onInterrupt() {}

    /**
     * স্ক্রিনের structured UI নোড: প্রতিটি এলিমেন্টের text, contentDescription,
     * clickable/editable ফ্ল্যাগ এবং center (x, y) coordinates — যাতে এজেন্ট
     * সরাসরি screen_tap(x, y) কল করতে পারে।
     */
    fun collectScreenText(limit: Int = 4000): String {
        val sb = StringBuilder()
        fun walk(node: AccessibilityNodeInfo?, depth: Int) {
            if (node == null || sb.length > limit) return
            val text = node.text?.toString()?.trim().orEmpty()
            val desc = node.contentDescription?.toString()?.trim().orEmpty()
            val label = if (text.isNotEmpty()) text else desc
            val interactive = node.isClickable || node.isEditable || node.isScrollable
            if (label.isNotEmpty() || interactive) {
                val b = android.graphics.Rect()
                node.getBoundsInScreen(b)
                val cx = b.centerX()
                val cy = b.centerY()
                val flags = buildString {
                    if (node.isClickable) append("[tap $cx,$cy]")
                    if (node.isEditable) append("[editable $cx,$cy]")
                    if (node.isScrollable) append("[scrollable]")
                }
                if (flags.isNotEmpty()) {
                    sb.appendLine("$label $flags")
                } else if (label.isNotEmpty()) {
                    sb.appendLine(label)
                }
            }
            for (i in 0 until node.childCount) walk(node.getChild(i), depth + 1)
        }
        walk(rootInActiveWindow, 0)
        return sb.toString().ifBlank { "(no text found on screen)" }
    }

    fun tap(x: Float, y: Float): Boolean =
        dispatchGesture(android.accessibilityservice.GestureDescription.Builder()
            .addStroke(android.accessibilityservice.GestureDescription.StrokeDescription(
                android.graphics.Path().apply { moveTo(x, y) }, 0, 60))
            .build(), null, null)

    fun swipe(x1: Float, y1: Float, x2: Float, y2: Float): Boolean =
        dispatchGesture(android.accessibilityservice.GestureDescription.Builder()
            .addStroke(android.accessibilityservice.GestureDescription.StrokeDescription(
                android.graphics.Path().apply {
                    moveTo(x1, y1); lineTo(x2, y2)
                }, 0, 250))
            .build(), null, null)

    fun typeText(text: String): Boolean {
        val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
            ?: rootInActiveWindow
            ?: return false
        val args = android.os.Bundle()
        args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
        return node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }

    fun goBack(): Boolean = performGlobalAction(GLOBAL_ACTION_BACK)
    fun goHome(): Boolean = performGlobalAction(GLOBAL_ACTION_HOME)

    /**
     * অ্যাপ খোলা — package ID অথবা মানুষের বলা নাম ("whatsapp", "youtube",
     * "chrome", "settings") দুটোই কাজ করে: ইনস্টলড অ্যাপের label-এর সাথে
     * case-insensitive মিলিয়ে সঠিক package বের করা হয়।
     */
    fun openApp(packageName: String): Boolean {
        val resolved = resolveAppName(packageName) ?: return false
        val intent = packageManager.getLaunchIntentForPackage(resolved) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try { startActivity(intent); true } catch (e: Exception) { false }
    }

    /** নাম → package ID রিসলভার (PackageManager.getInstalledApplications)। */
    private fun resolveAppName(query: String): String? {
        val q = query.trim()
        if (q.isEmpty()) return null
        if (q.contains('.')) {
            // দেখতে আসল package ID-র মতো (যেমন com.whatsapp)।
            if (packageManager.getLaunchIntentForPackage(q) != null) return q
        }
        val want = q.lowercase().removePrefix("open ").removePrefix("the ")
        var best: Pair<String, Int>? = null
        for (app in packageManager.getInstalledApplications(0)) {
            val label = packageManager.getApplicationLabel(app).toString().lowercase()
            if (label == want) return app.packageName
            if (label.contains(want) || want.contains(label)) {
                val score = if (label.startsWith(want)) 2 else 1
                if (best == null || score > best.second) best = Pair(app.packageName, score)
            }
        }
        return best?.first
    }

    fun isAccessibilityEnabled(): Boolean {
        val enabled = Settings.Secure.getString(
            contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: ""
        return enabled.contains("$packageName/.SeekHunterAccessibilityService") ||
                enabled.contains(packageName)
    }
}
