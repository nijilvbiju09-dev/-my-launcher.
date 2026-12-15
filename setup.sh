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
  </application>
</manifest>
EOF

cat > app/src/main/java/com/alan/launcher/MainActivity.kt <<'EOF'
package com.alan.launcher

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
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
