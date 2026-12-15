set -e
mkdir -p app/src/main/java/com/alan/launcher app/src/main/assets
cp index.html app/src/main/assets/index.html

cat > settings.gradle <<'EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "Launcher"
include ':app'
EOF

cat > build.gradle <<'EOF'
plugins {
  id 'com.android.application' version '8.5.2' apply false
  id 'org.jetbrains.kotlin.android' version '1.9.24' apply false
}
EOF

cat > gradle.properties <<'EOF'
org.gradle.jvmargs=-Xmx2g
EOF

cat > app/build.gradle <<'EOF'
plugins {
  id 'com.android.application'
  id 'org.jetbrains.kotlin.android'
}
android {
  namespace 'com.alan.launcher'
  compileSdk 34
  defaultConfig {
    applicationId 'com.alan.launcher'
    minSdk 24
    targetSdk 34
    versionCode 1
    versionName '1.0'
  }
  compileOptions {
    sourceCompatibility JavaVersion.VERSION_17
    targetCompatibility JavaVersion.VERSION_17
  }
  kotlinOptions { jvmTarget = '17' }
}
EOF

cat > app/src/main/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
  <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
  <uses-permission android:name="android.permission.WRITE_SETTINGS"/>
  <uses-permission android:name="android.permission.ACCESS_NOTIFICATION_POLICY"/>
  <queries>
    <intent>
      <action android:name="android.intent.action.MAIN"/>
      <category android:name="android.intent.category.LAUNCHER"/>
    </intent>
  </queries>
  <application
      android:label="Launcher"
      android:theme="@android:style/Theme.DeviceDefault.NoActionBar">
    <activity
        android:name=".MainActivity"
        android:exported="true"
        android:launchMode="singleTask"
        android:stateNotNeeded="true"
        android:screenOrientation="portrait"
        android:configChanges="orientation|screenSize|keyboardHidden|smallestScreenSize|screenLayout">
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.HOME"/>
        <category android:name="android.intent.category.DEFAULT"/>
      </intent-filter>
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
      </intent-filter>
    </activity>
    <service
        android:name=".NLS"
        android:exported="true"
        android:label="Launcher"
        android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE">
      <intent-filter>
        <action android:name="android.service.notification.NotificationListenerService"/>
      </intent-filter>
    </service>
  </application>
</manifest>
EOF

cat > app/src/main/java/com/alan/launcher/MainActivity.kt <<'EOF'
package com.alan.launcher

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.app.NotificationManager
import android.content.ComponentName
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.provider.AlarmClock
import android.provider.MediaStore
import android.view.KeyEvent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.TrafficStats
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.telephony.PhoneStateListener
import android.telephony.SignalStrength
import android.telephony.TelephonyManager
import android.util.Base64
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream

class MainActivity : Activity() {
    private lateinit var web: WebView
    private var chooser: ValueCallback<Array<Uri>>? = null
    private var sig = -1

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        web = WebView(this)
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.setBackgroundColor(Color.BLACK)
        web.webViewClient = WebViewClient()
        web.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(
                w: WebView?,
                cb: ValueCallback<Array<Uri>>?,
                p: FileChooserParams?
            ): Boolean {
                chooser?.onReceiveValue(null)
                chooser = cb
                val i = Intent(Intent.ACTION_GET_CONTENT)
                i.addCategory(Intent.CATEGORY_OPENABLE)
                i.type = "image/*"
                startActivityForResult(i, 7)
                return true
            }
        }
        web.addJavascriptInterface(Bridge(), "Android")
        setContentView(web)
        immersive()
        web.loadUrl("file:///android_asset/index.html")
        try {
            val tm = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
            tm.listen(object : PhoneStateListener() {
                override fun onSignalStrengthsChanged(s: SignalStrength?) {
                    sig = s?.level ?: -1
                }
            }, PhoneStateListener.LISTEN_SIGNAL_STRENGTHS)
        } catch (e: Exception) { }
    }

    @Suppress("DEPRECATION")
    private fun immersive() {
        if (Build.VERSION.SDK_INT >= 28) {
            val lp = window.attributes
            lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = lp
        }
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let {
                it.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            window.decorView.systemUiVisibility = (View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_FULLSCREEN
                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) immersive()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 7) {
            val u = data?.data
            chooser?.onReceiveValue(if (resultCode == RESULT_OK && u != null) arrayOf(u) else null)
            chooser = null
        } else {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        web.evaluateJavascript("home()", null)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        web.evaluateJavascript("home()", null)
    }

    inner class Bridge {
        @JavascriptInterface
        fun apps(): String {
            val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            val arr = JSONArray()
            for (r in packageManager.queryIntentActivities(i, 0)) {
                if (r.activityInfo.packageName == packageName) continue
                val o = JSONObject()
                o.put("n", r.loadLabel(packageManager).toString())
                o.put("p", r.activityInfo.packageName)
                o.put("c", if (Build.VERSION.SDK_INT >= 26) r.activityInfo.applicationInfo.category else -1)
                arr.put(o)
            }
            return arr.toString()
        }

        @JavascriptInterface
        fun icon(p: String): String {
            return try {
                val d = packageManager.getApplicationIcon(p)
                val bm = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
                d.setBounds(0, 0, 96, 96)
                d.draw(Canvas(bm))
                val o = ByteArrayOutputStream()
                bm.compress(Bitmap.CompressFormat.PNG, 100, o)
                "data:image/png;base64," + Base64.encodeToString(o.toByteArray(), Base64.NO_WRAP)
            } catch (e: Exception) { "" }
        }

        @JavascriptInterface
        fun launch(p: String) {
            val i = packageManager.getLaunchIntentForPackage(p)
            if (i != null) startActivity(i)
        }

        private var torchId: String? = null
        private var askedWrite = false

        @JavascriptInterface
        fun panel(k: String) {
            try {
                val i: Intent = when (k) {
                    "timer" -> Intent(AlarmClock.ACTION_SHOW_TIMERS)
                    "calc" -> Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_CALCULATOR)
                    "cam" -> Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)
                    "qr" -> Intent(Intent.ACTION_VIEW, Uri.parse("google://lens"))
                    "wifi" -> Intent(if (Build.VERSION.SDK_INT >= 30) Settings.Panel.ACTION_WIFI else Settings.ACTION_WIFI_SETTINGS)
                    "net" -> Intent(if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_INTERNET_CONNECTIVITY else Settings.ACTION_WIRELESS_SETTINGS)
                    "bt" -> Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                    "air" -> Intent(Settings.ACTION_AIRPLANE_MODE_SETTINGS)
                    "cast" -> Intent(Settings.ACTION_CAST_SETTINGS)
                    "nls" -> Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                    else -> Intent(Settings.ACTION_SETTINGS)
                }
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    startActivity(i)
                } catch (e: Exception) {
                    if (k == "qr") {
                        val c = Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)
                        c.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(c)
                    }
                }
            } catch (e: Exception) { }
        }

        @JavascriptInterface
        fun torch(on: Boolean) {
            try {
                val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
                val id = torchId ?: cm.cameraIdList.firstOrNull {
                    cm.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                }
                torchId = id
                if (id != null) cm.setTorchMode(id, on)
            } catch (e: Exception) { }
        }

        private fun sid(k: String): Int = when (k) {
            "r" -> AudioManager.STREAM_RING
            "a" -> AudioManager.STREAM_ALARM
            "n" -> AudioManager.STREAM_NOTIFICATION
            else -> AudioManager.STREAM_MUSIC
        }

        private fun w(): Boolean {
            if (Settings.System.canWrite(this@MainActivity)) return true
            if (!askedWrite) {
                askedWrite = true
                val i = Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, Uri.parse("package:" + packageName))
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(i)
            }
            return false
        }

        @JavascriptInterface
        fun vol(k: String): Int {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            return am.getStreamVolume(sid(k)) * 100 / maxOf(1, am.getStreamMaxVolume(sid(k)))
        }

        @JavascriptInterface
        fun setVol(k: String, p: Int) {
            try {
                val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                am.setStreamVolume(sid(k), p * am.getStreamMaxVolume(sid(k)) / 100, 0)
            } catch (e: Exception) { }
        }

        @JavascriptInterface
        fun setBright(p: Int) {
            try {
                if (w()) {
                    Settings.System.putInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE, Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL)
                    Settings.System.putInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS, maxOf(1, p * 255 / 100))
                }
            } catch (e: Exception) { }
        }

        @JavascriptInterface
        fun setAutoBright(on: Boolean) {
            try {
                if (w()) Settings.System.putInt(
                    contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE,
                    if (on) Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC else Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL
                )
            } catch (e: Exception) { }
        }

        @JavascriptInterface
        fun setRot(on: Boolean) {
            try {
                if (w()) Settings.System.putInt(contentResolver, Settings.System.ACCELEROMETER_ROTATION, if (on) 1 else 0)
            } catch (e: Exception) { }
        }

        @JavascriptInterface
        fun dnd(): Int {
            return try {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (!nm.isNotificationPolicyAccessGranted) {
                    val i = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(i)
                    -1
                } else if (nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL) {
                    nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
                    1
                } else {
                    nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALL)
                    0
                }
            } catch (e: Exception) { -1 }
        }

        @JavascriptInterface
        fun media(c: String) {
            try {
                val code = when (c) {
                    "prev" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
                    "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
                    else -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
                }
                val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
                am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
            } catch (e: Exception) { }
        }

        @JavascriptInterface
        fun nowPlaying(): String {
            val o = JSONObject()
            o.put("ok", 1)
            try {
                val msm = getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
                val c = msm.getActiveSessions(ComponentName(this@MainActivity, NLS::class.java)).firstOrNull()
                if (c != null) {
                    val m = c.metadata
                    o.put("t", m?.getString(MediaMetadata.METADATA_KEY_TITLE) ?: "")
                    o.put("a", m?.getString(MediaMetadata.METADATA_KEY_ARTIST) ?: "")
                    o.put("p", if (c.playbackState?.state == PlaybackState.STATE_PLAYING) 1 else 0)
                }
            } catch (e: SecurityException) {
                o.put("ok", 0)
            } catch (e: Exception) { }
            return o.toString()
        }

        @JavascriptInterface
        fun ccState(): String {
            val o = JSONObject()
            fun g(d: Int, f: () -> Int): Int = try { f() } catch (e: Exception) { d }
            o.put("air", g(0) { Settings.Global.getInt(contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0) })
            o.put("rot", g(1) { Settings.System.getInt(contentResolver, Settings.System.ACCELEROMETER_ROTATION, 1) })
            o.put("abr", g(0) { Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE, 0) })
            o.put("br", g(50) { Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS, 128) * 100 / 255 })
            o.put("dnd", g(0) {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL) 0 else 1
            })
            o.put("vm", vol("m"))
            o.put("vr", vol("r"))
            o.put("va", vol("a"))
            o.put("vn", vol("n"))
            return o.toString()
        }

        @Suppress("DEPRECATION")
        @JavascriptInterface
        fun status(): String {
            val o = JSONObject()
            try {
                val bi = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                val lv = bi?.getIntExtra("level", 0) ?: 0
                val sc = bi?.getIntExtra("scale", 100) ?: 100
                o.put("b", if (sc > 0) lv * 100 / sc else 0)
                o.put("c", if ((bi?.getIntExtra("plugged", 0) ?: 0) != 0) 1 else 0)
            } catch (e: Exception) {
                o.put("b", 0)
                o.put("c", 0)
            }
            var w = -1
            try {
                val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                val nc = cm.getNetworkCapabilities(cm.activeNetwork)
                if (nc != null && nc.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    w = WifiManager.calculateSignalLevel(wm.connectionInfo.rssi, 5)
                }
            } catch (e: Exception) { }
            o.put("w", w)
            o.put("bt", try { Settings.Global.getInt(contentResolver, "bluetooth_on", 0) } catch (e: Exception) { 0 })
            o.put("s", sig)
            o.put("rx", TrafficStats.getTotalRxBytes() + TrafficStats.getTotalTxBytes())
            return o.toString()
        }
    }
}
EOF

cat > app/src/main/java/com/alan/launcher/NLS.kt <<'EOF'
package com.alan.launcher

import android.service.notification.NotificationListenerService

class NLS : NotificationListenerService()
EOF
