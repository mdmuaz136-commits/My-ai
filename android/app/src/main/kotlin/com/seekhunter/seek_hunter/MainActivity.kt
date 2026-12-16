package com.seekhunter.seek_hunter

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeBridge.register(flutterEngine)
        // Runtime permission popups-এর জন্য আসল Activity দরকার
        // (ActivityCompat.requestPermissions Activity context চায়)।
        NativeBridge.activity = this
    }

    override fun onDestroy() {
        if (NativeBridge.activity === this) NativeBridge.activity = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4242) NativeBridge.onPermissionResult()
    }
}
