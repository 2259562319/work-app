#!/bin/bash
set -e

# ---------- 版本号单一来源：version.json ----------
VER_CODE=$(grep -o '"versionCode"[[:space:]]*:[[:space:]]*[0-9]*' version.json | grep -o '[0-9]*')
VER_NAME=$(grep '"versionName"' version.json | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
[ -z "$VER_CODE" ] && VER_CODE=11
[ -z "$VER_NAME" ] && VER_NAME=5.0.0
echo "Build version: $VER_NAME (code $VER_CODE)"

# ---------- 固定签名：优先从入库的 base64 还原，保证每次覆盖安装签名一致 ----------
if [ -f mykey.b64 ]; then
    base64 -d mykey.b64 > mykey.jks 2>/dev/null || true
fi
if [ ! -f mykey.jks ] || ! keytool -list -keystore mykey.jks -storepass 123456 >/dev/null 2>&1; then
    rm -f mykey.jks
    keytool -genkey -v -keystore mykey.jks -storepass 123456 -alias mykey -keypass 123456 -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
fi

# ---------- Android SDK 路径写入 local.properties ----------
SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/lib/android-sdk}}"
echo "sdk.dir=$SDK_DIR" > local.properties

mkdir -p app/src/main/java/com/example/webview
mkdir -p app/src/main/assets
mkdir -p app/src/main/res/drawable
mkdir -p app/src/main/res/xml

cp index.html app/src/main/assets/

printf 'rootProject.name = "work-app"\ninclude \x27:app\x27\n' > settings.gradle

# 保持原有的 properties 写入
echo "android.useAndroidX=true" > gradle.properties
echo "android.enableJetifier=true" >> gradle.properties
echo "org.gradle.jvmargs=-Xmx2048m" >> gradle.properties

cat > build.gradle << 'GRADLE'
buildscript {
    repositories {
        google()
        mavenCentral()
        maven { url "https://maven.aliyun.com/repository/google" }
        maven { url "https://maven.aliyun.com/repository/public" }
    }
    dependencies { classpath "com.android.tools.build:gradle:8.2.2" }
}
allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url "https://maven.aliyun.com/repository/google" }
        maven { url "https://maven.aliyun.com/repository/public" }
    }
}
GRADLE

cat > app/build.gradle << APPGRADLE
apply plugin: 'com.android.application'
android {
    namespace 'com.example.webview'
    compileSdk 34
    defaultConfig {
        applicationId "com.example.webview"
        minSdk 21
        targetSdk 34
        versionCode ${VER_CODE}
        versionName "${VER_NAME}"
    }
    signingConfigs {
        release {
            storeFile file("../mykey.jks")
            storePassword "123456"
            keyAlias "mykey"
            keyPassword "123456"
        }
    }
    buildTypes {
        release { signingConfig signingConfigs.release }
        debug { signingConfig signingConfigs.release }
    }
    compileOptions {
        sourceCompatibility JavaVersion.VERSION_1_8
        targetCompatibility JavaVersion.VERSION_1_8
    }
}

configurations {
    all {
        exclude group: 'org.jetbrains.kotlin', module: 'kotlin-stdlib-jdk7'
        exclude group: 'org.jetbrains.kotlin', module: 'kotlin-stdlib-jdk8'
    }
}

dependencies {
    implementation 'androidx.core:core:1.12.0'
}
APPGRADLE

cat > app/src/main/res/drawable/ic_launcher.xml << 'SVG'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#1677FF" android:pathData="M0,0h108v108h-108z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M54,24c-16.54,0 -30,13.46 -30,30s13.46 30,30 30s30,-13.46 30,-30S70.54,24 54,24zM54,78c-13.23,0 -24,-10.77 -24,-24s10.77,-24 24,-24s24,10.77 24,24S67.23,78 54,78z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M57,40h-6v18l14.25,8.55l3,-4.95L57,55.5z"/>
</vector>
SVG

cat > app/src/main/res/drawable/ic_stat_anxin.xml << 'SVG'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp"
    android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFF" android:pathData="M11,13h-3v-1.8h3v-1.6l-3.2,-4.1h2.5l1.7,2.5l1.7,-2.5h2.5l-3.2,4.1v1.6h3v1.8h-3v2.5h-2z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M2,13.4c0,0.4 0.1,0.7 0.2,1h2.2c-0.2,-0.6 -0.3,-1.2 -0.3,-1.9c0,-4.2 3.4,-7.6 7.6,-7.6c0.4,0 0.9,0 1.3,0.1v-2c-0.4,0 -0.9,-0.1 -1.3,-0.1c-5.4,0 -9.7,4.4 -9.7,9.7z"/>
</vector>
SVG

cat > app/src/main/res/xml/file_paths.xml << 'XML'
<?xml version="1.0" encoding="utf-8"?>
<paths>
    <external-path name="download" path="Download/" />
</paths>
XML

cat > app/src/main/java/com/example/webview/IslandService.java << 'JAVA'
package com.example.webview;

import android.app.Service;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.provider.Settings;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.TextView;

/** 顶部仿灵动岛胶囊：短暂显示一条结果，自动收起 */
public class IslandService extends Service {

    public static final String EXTRA_TITLE = "title";
    public static final String EXTRA_TEXT = "text";
    public static final String EXTRA_MS = "ms";
    public static final String EXTRA_TONE = "tone";

    private WindowManager wm;
    private View island;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable hideTask = new Runnable() {
        @Override public void run() { dismiss(true); }
    };

    @Override public IBinder onBind(Intent intent) { return null; }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) { stopSelf(); return START_NOT_STICKY; }
        String title = intent.getStringExtra(EXTRA_TITLE);
        String text = intent.getStringExtra(EXTRA_TEXT);
        String tone = intent.getStringExtra(EXTRA_TONE);
        int ms = intent.getIntExtra(EXTRA_MS, 3600);
        try {
            show(title == null ? "" : title, text == null ? "" : text, tone == null ? "blue" : tone);
            handler.removeCallbacks(hideTask);
            handler.postDelayed(hideTask, Math.max(1200, ms));
        } catch (Exception e) {
            stopSelf();
        }
        return START_NOT_STICKY;
    }

    private int dp(float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics()));
    }

    private int accent(String tone) {
        if ("green".equals(tone)) return Color.parseColor("#0EA47A");
        if ("red".equals(tone)) return Color.parseColor("#E5484D");
        if ("orange".equals(tone)) return Color.parseColor("#E8642C");
        return Color.parseColor("#2F6BFF");
    }

    private void show(String title, String text, String tone) {
        if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this)) { stopSelf(); return; }
        dismiss(false);
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        if (wm == null) { stopSelf(); return; }

        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.HORIZONTAL);
        box.setGravity(Gravity.CENTER_VERTICAL);
        box.setPadding(dp(12), dp(7), dp(16), dp(7));

        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.parseColor("#0C0E14"));
        bg.setCornerRadius(dp(24));
        bg.setStroke(dp(1), Color.parseColor("#2B3140"));
        box.setBackground(bg);
        box.setElevation(dp(10));

        TextView badge = new TextView(this);
        badge.setText("¥");
        badge.setTextColor(Color.WHITE);
        badge.setTextSize(11);
        badge.setTypeface(Typeface.DEFAULT_BOLD);
        badge.setGravity(Gravity.CENTER);
        GradientDrawable bbg = new GradientDrawable();
        bbg.setColor(accent(tone));
        bbg.setCornerRadius(dp(10));
        badge.setBackground(bbg);
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(dp(20), dp(20));
        blp.rightMargin = dp(9);
        box.addView(badge, blp);

        TextView tv = new TextView(this);
        tv.setText(text);
        tv.setTextColor(Color.WHITE);
        tv.setTextSize(12.5f);
        tv.setSingleLine(true);
        tv.setEllipsize(android.text.TextUtils.TruncateAt.END);
        tv.setTypeface(Typeface.DEFAULT_BOLD);
        box.addView(tv);

        int flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                Build.VERSION.SDK_INT >= 26
                        ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                        : WindowManager.LayoutParams.TYPE_PHONE,
                flags,
                android.graphics.PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        lp.y = dp(8);
        lp.windowAnimations = 0;

        island = box;
        wm.addView(box, lp);

        box.setAlpha(0f);
        box.setTranslationY(-dp(26));
        box.setScaleX(0.94f);
        box.setScaleY(0.94f);
        box.animate().alpha(1f).translationY(0f).scaleX(1f).scaleY(1f).setDuration(240).start();
    }

    private void dismiss(boolean animate) {
        final View v = island;
        island = null;
        if (v == null) { if (animate) stopSelf(); return; }
        if (!animate) {
            try { if (wm != null) wm.removeView(v); } catch (Exception ignore) {}
            stopSelf();
            return;
        }
        v.animate().alpha(0f).translationY(-dp(18)).scaleX(0.96f).scaleY(0.96f).setDuration(180)
                .withEndAction(new Runnable() {
                    @Override public void run() {
                        try { if (wm != null) wm.removeView(v); } catch (Exception ignore) {}
                        stopSelf();
                    }
                }).start();
    }

    @Override
    public void onDestroy() {
        handler.removeCallbacks(hideTask);
        final View v = island;
        island = null;
        if (v != null) {
            try { if (wm != null) wm.removeView(v); } catch (Exception ignore) {}
        }
        super.onDestroy();
    }
}
JAVA

cat > app/src/main/AndroidManifest.xml << 'XML'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>

    <application
        android:label="安心工时"
        android:icon="@drawable/ic_launcher"
        android:theme="@android:style/Theme.Material.Light.NoActionBar"
        android:usesCleartextTraffic="true">

        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".IslandService"
            android:exported="false" />

        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="com.example.webview.fileprovider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/file_paths" />
        </provider>
    </application>
</manifest>
XML

cat > app/src/main/java/com/example/webview/MainActivity.java << 'JAVA'
package com.example.webview;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.DownloadManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.ContentValues;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.provider.MediaStore;
import android.provider.Settings;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import android.webkit.WebSettings;
import android.webkit.WebChromeClient;
import android.webkit.JsPromptResult;
import android.webkit.JsResult;
import android.webkit.ValueCallback;
import android.graphics.Color;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.os.Build;
import android.widget.EditText;
import android.widget.Toast;
import java.io.File;
import java.io.FileInputStream;
import java.security.MessageDigest;
import android.content.pm.PackageInfo;
import android.content.pm.Signature;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.BufferedReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import android.content.ClipData;
import android.content.ClipboardManager;
import androidx.core.content.FileProvider;
import java.io.File;

public class MainActivity extends Activity {
    private static final int FILE_CHOOSER_REQUEST = 1001;
    private WebView webView;
    private long downloadId = -1;
    private String apkUrl;
    private volatile boolean downloadFailed = false;
    private volatile boolean downloadFinished = false;
    private File currentApkFile;
    private ValueCallback<Uri[]> filePathCallback;

    /* ============ 更新包安全校验 ============
     * 下载源（各种镜像）属于第三方，任何一条都可能被劫持换成假包。
     * 所以安装前在本机做三重校验：大小 → 签名证书指纹 → 包名/版本。
     * 证书指纹写死在原生代码里，改 JS 也绕不过去。 */
    private static final String EXPECTED_CERT_SHA256 = "fef712bce8908f2dcde6ad777d9c28daa28695d3268191b6aa8e4d3fa11abd2b";
    private static final String EXPECTED_PKG_NAME = "com.example.webview";
    private static final long MIN_APK_BYTES = 65536;
    private volatile String expectedApkSha = "";
    private volatile long expectedApkSize = 0;

    private static final String CH_STATUS = "anxin_status";
    private static final String CH_ALERT = "anxin_alert";
    private static final int NOTI_SUMMARY = 1001;
    private static final int REQ_POST_NOTI = 1002;
    private long lastBackAt = 0;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        Window window = getWindow();
        window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS);
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.setStatusBarContrastEnforced(false);
            window.setNavigationBarContrastEnforced(false);
        }
        window.getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        );

        setupChannels();

        webView = new WebView(this);
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        // 页面全部来自本机 assets，不需要读本地文件系统，关掉更安全（assets 仍可访问）
        s.setAllowFileAccess(false);
        s.setAllowFileAccessFromFileURLs(false);
        s.setAllowUniversalAccessFromFileURLs(false);
        s.setSavePassword(false);
        s.setSaveFormData(false);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        }
        // 正式包关闭 WebView 远程调试，防止有人用 chrome://inspect 注入脚本
        try { WebView.setWebContentsDebuggingEnabled(false); } catch (Throwable ignore) {}

        webView.addJavascriptInterface(new WebAppInterface(), "AndroidApp");

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onJsAlert(WebView view, String url, String message, final JsResult result) {
                new AlertDialog.Builder(MainActivity.this)
                        .setMessage(message)
                        .setPositiveButton("知道了", new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface d, int w) { result.confirm(); }
                        })
                        .setOnCancelListener(new DialogInterface.OnCancelListener() {
                            public void onCancel(DialogInterface d) { result.confirm(); }
                        })
                        .show();
                return true;
            }

            @Override
            public boolean onJsConfirm(WebView view, String url, String message, final JsResult result) {
                new AlertDialog.Builder(MainActivity.this)
                        .setMessage(message)
                        .setPositiveButton("确定", new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface d, int w) { result.confirm(); }
                        })
                        .setNegativeButton("取消", new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface d, int w) { result.cancel(); }
                        })
                        .setOnCancelListener(new DialogInterface.OnCancelListener() {
                            public void onCancel(DialogInterface d) { result.cancel(); }
                        })
                        .show();
                return true;
            }

            @Override
            public boolean onJsPrompt(WebView view, String url, String message, String defaultValue, final JsPromptResult result) {
                final EditText input = new EditText(MainActivity.this);
                input.setText(defaultValue == null ? "" : defaultValue);
                input.setSelection(input.getText().length());
                new AlertDialog.Builder(MainActivity.this)
                        .setMessage(message)
                        .setView(input)
                        .setPositiveButton("确定", new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface d, int w) { result.confirm(input.getText().toString()); }
                        })
                        .setNegativeButton("取消", new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface d, int w) { result.cancel(); }
                        })
                        .setOnCancelListener(new DialogInterface.OnCancelListener() {
                            public void onCancel(DialogInterface d) { result.cancel(); }
                        })
                        .show();
                return true;
            }

            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> cb, FileChooserParams params) {
                if (filePathCallback != null) { filePathCallback.onReceiveValue(null); }
                filePathCallback = cb;
                Intent intent = params.createIntent();
                try {
                    startActivityForResult(intent, FILE_CHOOSER_REQUEST);
                } catch (Exception e) {
                    filePathCallback = null;
                    Toast.makeText(MainActivity.this, "无法打开文件选择器", Toast.LENGTH_SHORT).show();
                    return false;
                }
                return true;
            }
        });

        webView.setBackgroundColor(Color.TRANSPARENT);
        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        webView.loadUrl("file:///android_asset/index.html");
        setContentView(webView);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            registerReceiver(onDownloadComplete, new IntentFilter(DownloadManager.ACTION_DOWNLOAD_COMPLETE), Context.RECEIVER_EXPORTED);
        } else {
            registerReceiver(onDownloadComplete, new IntentFilter(DownloadManager.ACTION_DOWNLOAD_COMPLETE));
        }
    }

    public class WebAppInterface {
        @JavascriptInterface
        public int getVersionCode() {
            try {
                return getPackageManager().getPackageInfo(getPackageName(), 0).versionCode;
            } catch (Exception e) {
                return 0;
            }
        }

        @JavascriptInterface
        public void downloadAndInstall(String url) {
            expectedApkSha = "";
            expectedApkSize = 0;
            doDownloadApk(url);
        }

        /** 带校验信息的下载：sha256/size 来自 version.json，任何一个不符都不允许安装 */
        @JavascriptInterface
        public void downloadAndInstallVerified(String url, String sha256, String expectSize) {
            expectedApkSha = sha256 == null ? "" : sha256.trim().toLowerCase();
            long size = 0;
            try { size = Long.parseLong(expectSize == null ? "" : expectSize.trim()); } catch (Exception ignore) {}
            expectedApkSize = size;
            doDownloadApk(url);
        }

        /** 给设置页显示用的安全信息 */
        @JavascriptInterface
        public String getSecurityInfo() {
            int cur = 0;
            try { cur = getPackageManager().getPackageInfo(getPackageName(), 0).versionCode; } catch (Exception ignore) {}
            return "{\"cert\":\"" + EXPECTED_CERT_SHA256 + "\",\"pkg\":\"" + EXPECTED_PKG_NAME
                    + "\",\"versionCode\":" + cur + ",\"minBytes\":" + MIN_APK_BYTES + "}";
        }

        private void doDownloadApk(String url) {
            apkUrl = url;
            downloadFailed = false;
            downloadFinished = false;

            // 只走 https：明文 http 链路上谁都能把包换掉
            if (url == null || !url.startsWith("https://")) {
                downloadFailed = true;
                downloadId = -1;
                callJs("window.onUpdateVerifyFailed&&window.onUpdateVerifyFailed('insecure')");
                return;
            }

            File downloadDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
            // 清理历史更新残留包，避免同名复用装上旧版本
            File[] oldFiles = downloadDir.listFiles();
            if (oldFiles != null) {
                for (File f : oldFiles) {
                    String n = f.getName();
                    if (n.equals("update_app.apk") || n.startsWith("anxin_update_")) {
                        try { f.delete(); } catch (Exception ignore) {}
                    }
                }
            }

            String fileName = "anxin_update_" + System.currentTimeMillis() + ".apk";
            currentApkFile = new File(downloadDir, fileName);

            DownloadManager.Request request = new DownloadManager.Request(Uri.parse(url));
            request.setTitle("安心工时更新");
            request.setDescription("正在下载最新版本...");
            request.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
            request.setDestinationUri(Uri.fromFile(currentApkFile));

            DownloadManager manager = (DownloadManager) getSystemService(Context.DOWNLOAD_SERVICE);
            try {
                downloadId = manager.enqueue(request);
            } catch (Exception e) {
                downloadFailed = true;
                downloadId = -1;
            }
        }

        /** 下载进度：-1 空闲，-2 失败，0-100 进行中 */
        @JavascriptInterface
        public int getDownloadProgress() {
            if (downloadFailed) return -2;
            if (downloadId < 0) return -1;
            DownloadManager manager = (DownloadManager) getSystemService(Context.DOWNLOAD_SERVICE);
            Cursor c = null;
            try {
                c = manager.query(new DownloadManager.Query().setFilterById(downloadId));
                if (c == null || !c.moveToFirst()) return -1;
                int status = c.getInt(c.getColumnIndex(DownloadManager.COLUMN_STATUS));
                if (status == DownloadManager.STATUS_FAILED) { downloadFailed = true; return -2; }
                if (status == DownloadManager.STATUS_SUCCESSFUL) return 100;
                long done = c.getLong(c.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR));
                long total = c.getLong(c.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES));
                if (status == DownloadManager.STATUS_PAUSED || status == DownloadManager.STATUS_PENDING) return 0;
                if (total <= 0) return 1;
                return (int) Math.min(99, done * 100 / total);
            } catch (Exception e) {
                return -1;
            } finally {
                if (c != null) c.close();
            }
        }

        @JavascriptInterface
        public void cancelDownload() {
            try {
                if (downloadId >= 0) {
                    DownloadManager manager = (DownloadManager) getSystemService(Context.DOWNLOAD_SERVICE);
                    manager.remove(downloadId);
                }
            } catch (Exception ignore) {}
            downloadId = -1;
            downloadFailed = false;
        }

        /** 版本信息拉取：走原生，绕开 WebView 的跨域限制，可设超时 */
        @JavascriptInterface
        public String httpGetText(String url, int timeoutMs) {
            if (url == null || !(url.startsWith("http://") || url.startsWith("https://"))) return "";
            HttpURLConnection conn = null;
            try {
                URL u = new URL(url);
                conn = (HttpURLConnection) u.openConnection();
                int t = timeoutMs > 0 ? timeoutMs : 6000;
                conn.setConnectTimeout(t);
                conn.setReadTimeout(t + 2000);
                conn.setInstanceFollowRedirects(true);
                conn.setRequestProperty("User-Agent", "AnxinGongshi/Android");
                conn.setRequestProperty("Cache-Control", "no-cache");
                int code = conn.getResponseCode();
                if (code < 200 || code >= 400) return "";
                InputStream is = conn.getInputStream();
                BufferedReader br = new BufferedReader(new InputStreamReader(is, "UTF-8"));
                StringBuilder sb = new StringBuilder();
                String line;
                while ((line = br.readLine()) != null) {
                    sb.append(line).append('\n');
                    if (sb.length() > 262144) break;
                }
                br.close();
                return sb.toString();
            } catch (Exception e) {
                return "";
            } finally {
                if (conn != null) conn.disconnect();
            }
        }

        @JavascriptInterface
        public boolean openUrl(String url) {
            try {
                Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                startActivity(i);
                return true;
            } catch (Exception e) {
                return false;
            }
        }

        @JavascriptInterface
        public void copyText(String text) {
            try {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                cm.setPrimaryClip(ClipData.newPlainText("安心工时", text == null ? "" : text));
            } catch (Exception ignore) {}
        }

        /** Android 8+ 需要「安装未知应用」授权 */
        @JavascriptInterface
        public boolean canInstallPackages() {
            if (Build.VERSION.SDK_INT < 26) return true;
            try {
                return getPackageManager().canRequestPackageInstalls();
            } catch (Exception e) {
                return true;
            }
        }

        @JavascriptInterface
        public void openInstallSettings() {
            if (Build.VERSION.SDK_INT < 26) return;
            try {
                Intent i = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + getPackageName()));
                startActivity(i);
            } catch (Exception e) {
                Toast.makeText(MainActivity.this, "请到系统设置里允许「安心工时」安装未知应用", Toast.LENGTH_LONG).show();
            }
        }

        // ================= 通知 =================
        @JavascriptInterface
        public boolean hasNotificationPermission() {
            if (Build.VERSION.SDK_INT >= 33) {
                return checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED;
            }
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            return nm != null && nm.areNotificationsEnabled();
        }

        @JavascriptInterface
        public void requestNotificationPermission() {
            if (Build.VERSION.SDK_INT >= 33 && !hasNotificationPermission()) {
                requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, REQ_POST_NOTI);
            }
        }

        @JavascriptInterface
        public void notifySummary(final String title, final String text) {
            if (!hasNotificationPermission()) return;
            setupChannels();
            try {
                Notification.Builder b;
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    b = new Notification.Builder(MainActivity.this, CH_STATUS);
                } else {
                    b = new Notification.Builder(MainActivity.this);
                }
                b.setSmallIcon(R.drawable.ic_stat_anxin)
                 .setContentTitle(title == null ? "安心工时" : title)
                 .setContentText(text == null ? "" : text)
                 .setStyle(new Notification.BigTextStyle().bigText(text == null ? "" : text))
                 .setShowWhen(false)
                 .setOnlyAlertOnce(true)
                 .setOngoing(false)
                 .setAutoCancel(false);

                int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
                if (Build.VERSION.SDK_INT >= 23) piFlags |= PendingIntent.FLAG_IMMUTABLE;
                Intent open = new Intent(MainActivity.this, MainActivity.class);
                open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
                b.setContentIntent(PendingIntent.getActivity(MainActivity.this, 0, open, piFlags));

                NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
                if (nm != null) nm.notify(NOTI_SUMMARY, b.build());
            } catch (Exception e) {}
        }

        @JavascriptInterface
        public void cancelSummary() {
            try {
                NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
                if (nm != null) nm.cancel(NOTI_SUMMARY);
            } catch (Exception e) {}
        }

        // ================= 灵动岛浮层 =================
        @JavascriptInterface
        public boolean hasOverlayPermission() {
            return Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(MainActivity.this);
        }

        @JavascriptInterface
        public void requestOverlayPermission() {
            if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(MainActivity.this)) {
                try {
                    Intent i = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:" + getPackageName()));
                    startActivity(i);
                } catch (Exception e) {
                    Toast.makeText(MainActivity.this, "请到系统设置里允许「显示在其他应用上层」", Toast.LENGTH_LONG).show();
                }
            }
        }

        @JavascriptInterface
        public void islandShow(String title, String text, int seconds, String tone) {
            if (!hasOverlayPermission()) return;
            try {
                Intent i = new Intent(MainActivity.this, IslandService.class);
                i.putExtra(IslandService.EXTRA_TITLE, title);
                i.putExtra(IslandService.EXTRA_TEXT, text);
                i.putExtra(IslandService.EXTRA_MS, seconds > 0 ? seconds * 1000 : 3600);
                i.putExtra(IslandService.EXTRA_TONE, tone);
                startService(i);
            } catch (Exception e) {}
        }

        @JavascriptInterface
        public void vibrate(int ms) {
            try {
                android.os.Vibrator v = (android.os.Vibrator) getSystemService(Context.VIBRATOR_SERVICE);
                if (v == null) return;
                if (Build.VERSION.SDK_INT >= 26) {
                    v.vibrate(android.os.VibrationEffect.createOneShot(ms <= 0 ? 12 : ms, android.os.VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    v.vibrate(ms <= 0 ? 12 : ms);
                }
            } catch (Exception e) {}
        }

        // ================= 导出文件 =================
        @JavascriptInterface
        public String saveText(String fileName, String content) {
            if (fileName == null || content == null) return "";
            try {
                if (Build.VERSION.SDK_INT >= 29) {
                    ContentValues cv = new ContentValues();
                    cv.put(MediaStore.MediaColumns.DISPLAY_NAME, fileName);
                    cv.put(MediaStore.MediaColumns.MIME_TYPE, "text/csv");
                    cv.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/安心工时");
                    Uri uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                    if (uri == null) return "";
                    OutputStream os = getContentResolver().openOutputStream(uri);
                    if (os == null) return "";
                    os.write(content.getBytes("UTF-8"));
                    os.flush();
                    os.close();
                    return "下载/安心工时/" + fileName;
                }
                File dir = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "安心工时");
                if (!dir.exists()) dir.mkdirs();
                File f = new File(dir, fileName);
                FileOutputStream fos = new FileOutputStream(f);
                fos.write(content.getBytes("UTF-8"));
                fos.flush();
                fos.close();
                return f.getAbsolutePath();
            } catch (Exception e) {
                return "";
            }
        }
    }

    private void setupChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        try {
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm == null) return;
            NotificationChannel c1 = new NotificationChannel(CH_STATUS, "工时状态", NotificationManager.IMPORTANCE_LOW);
            c1.setDescription("常驻显示本月到手与今日记录");
            c1.setShowBadge(false);
            c1.enableVibration(false);
            nm.createNotificationChannel(c1);
            NotificationChannel c2 = new NotificationChannel(CH_ALERT, "记账提醒", NotificationManager.IMPORTANCE_DEFAULT);
            c2.setDescription("保存记录与提醒补记");
            nm.createNotificationChannel(c2);
        } catch (Exception e) {}
    }

    @Override
    public void onBackPressed() {
        if (webView == null) { super.onBackPressed(); return; }
        webView.evaluateJavascript(
                "(function(){try{return (window.onAndroidBack && window.onAndroidBack()) ? '1' : '0';}catch(e){return '0';}})()",
                new ValueCallback<String>() {
                    @Override
                    public void onReceiveValue(String value) {
                        if (value != null && value.indexOf('1') >= 0) return;
                        long now = System.currentTimeMillis();
                        if (now - lastBackAt < 2000) {
                            finish();
                        } else {
                            lastBackAt = now;
                            if (webView != null) webView.evaluateJavascript("try{showToast('再按一次退出')}catch(e){}", null);
                        }
                    }
                });
    }

    /* ==================== 安装包校验 ==================== */
    private static String sha256Hex(File f) {
        InputStream in = null;
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            in = new FileInputStream(f);
            byte[] buf = new byte[16384];
            int n;
            while ((n = in.read(buf)) > 0) md.update(buf, 0, n);
            byte[] d = md.digest();
            StringBuilder sb = new StringBuilder(d.length * 2);
            for (int i = 0; i < d.length; i++) sb.append(String.format("%02x", d[i] & 0xff));
            return sb.toString();
        } catch (Exception e) {
            return "";
        } finally {
            try { if (in != null) in.close(); } catch (Exception ignore) {}
        }
    }

    private static String sha256Hex(byte[] data) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] d = md.digest(data);
            StringBuilder sb = new StringBuilder(d.length * 2);
            for (int i = 0; i < d.length; i++) sb.append(String.format("%02x", d[i] & 0xff));
            return sb.toString();
        } catch (Exception e) {
            return "";
        }
    }

    /** 取 APK 文件里签名证书的 SHA-256（空格分隔），取不到返回空串 */
    private String apkCertDigests(File apk) {
        try {
            PackageManager pm = getPackageManager();
            PackageInfo pi;
            Signature[] sigs = null;
            if (Build.VERSION.SDK_INT >= 28) {
                pi = pm.getPackageArchiveInfo(apk.getAbsolutePath(), PackageManager.GET_SIGNING_CERTIFICATES | PackageManager.GET_SIGNATURES);
                if (pi != null) {
                    try {
                        if (pi.signingInfo != null) sigs = pi.signingInfo.getApkContentsSigners();
                    } catch (Throwable ignore) { sigs = null; }
                    if ((sigs == null || sigs.length == 0) && pi.signatures != null) sigs = pi.signatures;
                }
            } else {
                pi = pm.getPackageArchiveInfo(apk.getAbsolutePath(), PackageManager.GET_SIGNATURES);
                if (pi != null) sigs = pi.signatures;
            }
            if (sigs == null || sigs.length == 0) return "";
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < sigs.length; i++) {
                sb.append(sha256Hex(sigs[i].toByteArray())).append(' ');
            }
            return sb.toString().trim();
        } catch (Throwable e) {
            return "";
        }
    }

    /**
     * 校验下载到的安装包。通过返回空串，否则返回原因码：
     * missing / truncated / size / hash / unparsable / package / downgrade / signature
     */
    private String verifyApkFile(File apk) {
        if (apk == null || !apk.exists()) return "missing";
        long len = apk.length();
        if (len < MIN_APK_BYTES) return "truncated";
        boolean hasSha = (expectedApkSha != null && expectedApkSha.length() == 64);
        // 有哈希就以哈希为准（不同构建环境下 zip 布局可能有几 KB 差异，大小只能当粗筛）
        if (hasSha) {
            if (!sha256Hex(apk).equals(expectedApkSha)) return "hash";
        } else if (expectedApkSize > 0 && len != expectedApkSize) {
            return "size";
        }
        PackageInfo pi;
        try {
            if (Build.VERSION.SDK_INT >= 28) {
                pi = getPackageManager().getPackageArchiveInfo(apk.getAbsolutePath(), PackageManager.GET_SIGNING_CERTIFICATES);
            } else {
                pi = getPackageManager().getPackageArchiveInfo(apk.getAbsolutePath(), PackageManager.GET_SIGNATURES);
            }
        } catch (Throwable e) {
            pi = null;
        }
        if (pi == null) return "unparsable";
        if (!EXPECTED_PKG_NAME.equals(pi.packageName)) return "package";
        int cur = 0;
        try { cur = getPackageManager().getPackageInfo(getPackageName(), 0).versionCode; } catch (Exception ignore) {}
        if (cur > 0 && pi.versionCode <= cur) return "downgrade";
        String certs = apkCertDigests(apk);
        if (certs.length() == 0 || certs.indexOf(EXPECTED_CERT_SHA256) < 0) return "signature";
        return "";
    }

    private void onApkRejected(String reason) {
        downloadFailed = true;
        if (currentApkFile != null && currentApkFile.exists()) {
            try { currentApkFile.delete(); } catch (Exception ignore) {}
        }
        String msg;
        if ("signature".equals(reason)) msg = "安装包签名不对，已拦截（下载源可能被替换）";
        else if ("hash".equals(reason)) msg = "安装包校验不一致，已拦截";
        else if ("package".equals(reason)) msg = "安装包不是「安心工时」，已拦截";
        else if ("downgrade".equals(reason)) msg = "安装包版本异常，已拦截";
        else if ("insecure".equals(reason)) msg = "只允许 https 下载，已拦截";
        else msg = "安装包不完整，正在换源重试…";
        Toast.makeText(MainActivity.this, msg, Toast.LENGTH_LONG).show();
        callJs("window.onUpdateVerifyFailed&&window.onUpdateVerifyFailed('" + reason + "')");
    }

    private final BroadcastReceiver onDownloadComplete = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            long id = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1);
            if (downloadId != id) return;

            DownloadManager manager = (DownloadManager) getSystemService(Context.DOWNLOAD_SERVICE);
            boolean success = false;
            Cursor cursor = null;
            try {
                cursor = manager.query(new DownloadManager.Query().setFilterById(id));
                if (cursor != null && cursor.moveToFirst()) {
                    int status = cursor.getInt(cursor.getColumnIndex(DownloadManager.COLUMN_STATUS));
                    if (status == DownloadManager.STATUS_SUCCESSFUL) success = true;
                }
            } catch (Exception e) {
                success = false;
            } finally {
                if (cursor != null) cursor.close();
            }

            if (!success) {
                downloadFailed = true;
                Toast.makeText(MainActivity.this, "当前下载源不可用，正在换源重试…", Toast.LENGTH_SHORT).show();
                callJs("window.onUpdateDownloadFailed&&window.onUpdateDownloadFailed()");
                return;
            }

            // 关键一步：装之前先验明正身
            String bad = verifyApkFile(currentApkFile);
            if (bad.length() > 0) {
                onApkRejected(bad);
                return;
            }

            downloadFinished = true;
            callJs("window.onUpdateDownloadDone&&window.onUpdateDownloadDone()");
            Toast.makeText(MainActivity.this, "下载完成，签名校验通过，准备安装…", Toast.LENGTH_SHORT).show();
            installApk(currentApkFile);
        }
    };

    private void callJs(final String js) {
        runOnUiThread(new Runnable() {
            public void run() {
                try { if (webView != null) webView.evaluateJavascript(js, null); } catch (Exception ignore) {}
            }
        });
    }

    private void installApk(File apkFile) {
        if (Build.VERSION.SDK_INT >= 26 && !getPackageManager().canRequestPackageInstalls()) {
            Toast.makeText(this, "请先允许「安心工时」安装应用，再点一次更新", Toast.LENGTH_LONG).show();
            try {
                startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + getPackageName())));
            } catch (Exception ignore) {}
            return;
        }
        Intent intent = new Intent(Intent.ACTION_VIEW);
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_GRANT_READ_URI_PERMISSION);

        Uri apkUri;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            apkUri = FileProvider.getUriForFile(this, "com.example.webview.fileprovider", apkFile);
        } else {
            apkUri = Uri.fromFile(apkFile);
        }
        intent.setDataAndType(apkUri, "application/vnd.android.package-archive");

        try {
            startActivity(intent);
        } catch (Exception e) {
            Toast.makeText(this, "安装失败，请检查是否允许了安装未知应用权限", Toast.LENGTH_LONG).show();
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == FILE_CHOOSER_REQUEST) {
            Uri[] results = null;
            if (resultCode == RESULT_OK && data != null && data.getData() != null) {
                results = new Uri[]{ data.getData() };
            }
            if (filePathCallback != null) {
                filePathCallback.onReceiveValue(results);
                filePathCallback = null;
            }
        }
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        try {
            unregisterReceiver(onDownloadComplete);
        } catch (Exception e) {}
    }
}
JAVA

# 【终极修复】强行注入 AndroidX 环境变量
gradle assembleDebug -Pandroid.useAndroidX=true -Pandroid.enableJetifier=true
