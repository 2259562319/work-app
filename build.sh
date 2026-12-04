#!/bin/bash
set -e

# 创建安卓项目所需的目录结构
mkdir -p app/src/main/java/com/example/webview
mkdir -p app/src/main/assets

# 核心：把你的网页文件塞进安卓的 assets 文件夹里
cp index.html app/src/main/assets/

# 配置项目结构
echo "include ':app'" > settings.gradle

# 配置使用阿里云镜像，加速下载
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

# 配置 App 的编译参数
cat > app/build.gradle << 'APPGRADLE'
apply plugin: 'com.android.application'
android {
    namespace 'com.example.webview'
    compileSdk 34
    defaultConfig { applicationId "com.example.webview"; minSdk 21; targetSdk 34 }
}
APPGRADLE

# 配置 App 的名称和权限（这里把标题改成了“工时记账”）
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

# 核心：编写 Java 代码，实现沉浸式全屏 WebView
cat > app/src/main/java/com/example/webview/MainActivity.java << 'JAVA'
package com.example.webview;
import android.app.Activity;
import android.os.Bundle;
import android.webkit.WebView;
import android.webkit.WebSettings;
import android.graphics.Color;
import android.view.View;
import android.view.Window;

public class MainActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        
        // 让顶部状态栏透明，内容全屏延伸
        Window window = getWindow();
        window.getDecorView().setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE |
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN |
            View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR // 状态栏黑色字体（配合白色背景）
        );
        window.setStatusBarColor(Color.TRANSPARENT);

        WebView webView = new WebView(this);
        WebSettings s = webView.getSettings();
        
        // 允许运行 JS 代码和本地存储（记住你的账目）
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        
        // 加载 assets 里的网页
        webView.loadUrl("file:///android_asset/index.html");
        
        // 防止网页滑动出现边缘阴影
        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        
        setContentView(webView);
    }
}
JAVA

# 执行打包
gradle assembleDebug
