#!/bin/bash
set -e

mkdir -p app/src/main/java/com/example/webview
mkdir -p app/src/main/assets

# 关键一步：把网页塞进安卓文件夹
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

cat > app/build.gradle << 'APPGRADLE'
apply plugin: 'com.android.application'
android {
    namespace 'com.example.webview'
    compileSdk 34
    defaultConfig { applicationId "com.example.webview"; minSdk 21; targetSdk 34 }
}
APPGRADLE

cat > app/src/main/AndroidManifest.xml << 'XML'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="工时记账" android:theme="@android:style/Theme.NoTitleBar">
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
public class MainActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        WebView webView = new WebView(this);
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        webView.loadUrl("file:///android_asset/index.html");
        setContentView(webView);
    }
}
JAVA

gradle assembleDebug
