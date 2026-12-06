#!/bin/bash
set -e

mkdir -p app/src/main/java/com/example/webview
mkdir -p app/src/main/assets
mkdir -p app/src/main/res/drawable

cp index.html app/src/main/assets/

echo "include ':app'" > settings.gradle

cat > build.gradle << 'GRADLE'
buildscript { 
    repositories { 
        maven { url "https://maven.aliyun.com/repository/google" }
        maven { url "https://maven.aliyun.com/repository/public" }
    } 
    dependencies { classpath "com.android.tools.build:gradle:8.2.2" } 
}
allprojects { 
    repositories { 
        maven { url "https://maven.aliyun.com/repository/google" }
        maven { url "https://maven.aliyun.com/repository/public" }
    } 
}
GRADLE

# 核心：解密固定签名，并增加版本号，防止系统拒绝覆盖
cat > app/build.gradle << 'APPGRADLE'
apply plugin: 'com.android.application'
android {
    namespace 'com.example.webview'
    compileSdk 34
    defaultConfig { 
        applicationId "com.example.webview"; 
        minSdk 21; 
        targetSdk 34 
        versionCode 2
        versionName "2.0.0"
    }
    signingConfigs {
        release {
            storeFile file("../my_release.jks")
            storePassword "123456"
            keyAlias "mykey"
            keyPassword "123456"
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.release
        }
        debug {
            signingConfig signingConfigs.release
        }
    }
}
APPGRADLE

# 自动生成固定签名的密钥文件
keytool -genkey -v -keystore my_release.jks -storepass 123456 -alias mykey -keypass 123456 -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" || true

cat > app/src/main/res/drawable/ic_launcher.xml << 'SVG'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#1677FF" android:pathData="M0,0h108v108h-108z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M54,24c-16.54,0 -30,13.46 -30,30s13.46,30 30,30s30,-13.46 30,-30S70.54,24 54,24zM54,78c-13.23,0 -24,-10.77 -24,-24s10.77,-24 24,-24s24,10.77 24,24S67.23,78 54,78z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M57,40h-6v18l14.25,8.55l3,-4.95L57,55.5z"/>
</vector>
SVG

cat > app/src/main/AndroidManifest.xml << 'XML'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="工时记账" android:icon="@drawable/ic_launcher" android:theme="@android:style/Theme.Material.Light.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
XML

cat > app/src/main/java/com/example/webview/MainActivity.java << 'JAVA'
package com.example.webview;
import android.app.Activity;
import android.os.Bundle;
import android.webkit.WebView;
import android.webkit.WebSettings;
import android.graphics.Color;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.os.Build;

public class MainActivity extends Activity {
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
        WebView webView = new WebView(this);
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            s.setForceDark(WebSettings.FORCE_DARK_AUTO);
        }
        webView.setBackgroundColor(Color.TRANSPARENT);
        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        webView.loadUrl("file:///android_asset/index.html");
        setContentView(webView);
    }
}
JAVA

gradle assembleDebug
