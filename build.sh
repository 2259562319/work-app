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

cat > app/src/main/res/xml/file_paths.xml << 'XML'
<?xml version="1.0" encoding="utf-8"?>
<paths>
    <external-path name="download" path="Download/" />
</paths>
XML

cat > app/src/main/AndroidManifest.xml << 'XML'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>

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
import android.app.DownloadManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import android.webkit.WebSettings;
import android.webkit.WebChromeClient;
import android.webkit.ValueCallback;
import android.graphics.Color;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.os.Build;
import android.widget.Toast;
import androidx.core.content.FileProvider;
import java.io.File;

public class MainActivity extends Activity {
    private static final int FILE_CHOOSER_REQUEST = 1001;
    private WebView webView;
    private long downloadId;
    private String apkUrl;
    private File currentApkFile;
    private ValueCallback<Uri[]> filePathCallback;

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

        webView = new WebView(this);
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            s.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
        }

        webView.addJavascriptInterface(new WebAppInterface(), "AndroidApp");

        webView.setWebChromeClient(new WebChromeClient() {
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
            apkUrl = url;
            Toast.makeText(MainActivity.this, "开始下载新版本...", Toast.LENGTH_SHORT).show();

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
            downloadId = manager.enqueue(request);
        }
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

            if (!success || currentApkFile == null || !currentApkFile.exists() || currentApkFile.length() == 0) {
                Toast.makeText(MainActivity.this, "下载失败，请检查网络后重试", Toast.LENGTH_LONG).show();
                return;
            }
            Toast.makeText(MainActivity.this, "下载完成，准备安装...", Toast.LENGTH_SHORT).show();
            installApk(currentApkFile);
        }
    };

    private void installApk(File apkFile) {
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
