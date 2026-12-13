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
# 壁纸原图放在资源里，按需由原生读给页面，避免把 index.html 撑大
# 仓库中不存原图，构建时用脚本现场生成，保证离线可复现
if [ ! -d walls ] || [ -z "$(ls -A walls 2>/dev/null)" ]; then
    echo "Generating wallpaper pack..."
    python3 -c "import PIL, numpy" 2>/dev/null || pip3 install --quiet --disable-pip-version-check pillow numpy
    PYTHONHASHSEED=0 WALLS_OUT=walls python3 - <<'PYEOF'
import os, math, random
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

OUT=os.environ.get('WALLS_OUT','walls')
os.makedirs(OUT, exist_ok=True)
W,H=1242,2688

SPECS=[
 ('w9',  '#06121F', ['#0E3B4A','#16706B','#8FD8C0','#1B2B5E'], '极光'),
 ('w10', '#191410', ['#3A2C22','#8A6A4F','#E4C9A8','#2A211B'], '奶咖'),
 ('w11', '#070B18', ['#0B1E3D','#1E4E8C','#6FA8FF','#0A1226'], '蓝调'),
 ('w12', '#1A0E16', ['#3A1A2C','#8C3F63','#FFC2D6','#2A1220'], '樱粉'),
 ('w13', '#0B0D10', ['#1A1F26','#3A424E','#8C97A6','#14181E'], '石墨'),
 ('w14', '#04121A', ['#062B36','#0E5A6B','#63C6C9','#041A24'], '深海'),
 ('w15', '#1A0D07', ['#3D1A0C','#A34B1E','#FFC08A','#2A120A'], '落日'),
 ('w16', '#120E1E', ['#2A1F45','#5B3F8C','#C9B4FF','#1B1530'], '薰衣草'),
 ('w17', '#08120C', ['#0E2A1B','#1F5C3A','#9BD9A8','#0D1F15'], '森绿'),
 ('w18', '#0A1116', ['#16262F','#2F5566','#A9CBD6','#111C22'], '雾蓝'),
 ('w19', '#1A0F10', ['#3A1E20','#8C5055','#E8B9A8','#2A1416'], '玫瑰金'),
 ('w20', '#080A16', ['#131A3A','#2A2F6B','#8E8FE0','#0C0F22'], '夜航'),
 ('w21', '#0C1218', ['#1B2A33','#3E5C69','#C7D8DC','#0F171C'], '云海'),
 ('w22', '#1B1206', ['#3A2710','#8A5B1E','#F0C583','#221708'], '琥珀'),
 ('w23', '#08080A', ['#161619','#3A3A40','#C8AE72','#0B0B0D'], '黑金'),
]

def blob_layer(size, blobs, color_list, rng):
    w,h=size
    arr=np.zeros((h,w,3), dtype=np.float32)
    yy,xx=np.mgrid[0:h,0:w].astype(np.float32)
    for (cx,cy,r,col,strength) in blobs:
        d=np.sqrt(((xx-cx)/r)**2+((yy-cy)/r)**2)
        m=np.clip(1.0-d,0,1)**2*strength
        c=np.array([int(col[1:3],16),int(col[3:5],16),int(col[5:7],16)],dtype=np.float32)
        arr+=m[...,None]*c
        # 归一化分母
        arr_den=None
    return arr

def make(spec):
    key,bg,cols,name=spec
    rng=random.Random(hash(key)&0xffff)
    w,h=W,H
    # 基础竖向渐变
    top=np.array([int(cols[0][1:3],16),int(cols[0][3:5],16),int(cols[0][5:7],16)],dtype=np.float32)
    mid=np.array([int(cols[1][1:3],16),int(cols[1][3:5],16),int(cols[1][5:7],16)],dtype=np.float32)
    bot=np.array([int(cols[3 if len(cols)>3 else -1][1:3],16),int(cols[3 if len(cols)>3 else -1][3:5],16),int(cols[3 if len(cols)>3 else -1][5:7],16)],dtype=np.float32)
    acc=np.array([int(cols[2][1:3],16),int(cols[2][3:5],16),int(cols[2][5:7],16)],dtype=np.float32)

    yy=np.linspace(0,1,h,dtype=np.float32)[:,None,None]
    base=top*(1-yy)+mid*yy

    # 光斑层（低分辨率再放大，得到柔和渐变）
    small_w,small_h=310,672
    yy2,xx2=np.mgrid[0:small_h,0:small_w].astype(np.float32)
    light=np.zeros((small_h,small_w,3),dtype=np.float32)
    blobs=[]
    for i in range(7):
        cx=rng.uniform(-0.15,1.15)*small_w
        cy=rng.uniform(-0.1,1.1)*small_h
        r=rng.uniform(0.18,0.55)*small_w
        st=rng.uniform(0.35,1.0)
        col= acc if i%3 else np.array([int(cols[1][1:3],16),int(cols[1][3:5],16),int(cols[1][5:7],16)],dtype=np.float32)
        blobs.append((cx,cy,r,col,st))
    for (cx,cy,r,col,st) in blobs:
        d=np.sqrt(((xx2-cx)/r)**2+((yy2-cy)/r)**2)
        m=np.clip(1.0-d,0,1)**2.2*st
        light+=m[...,None]*col
    light_img=Image.fromarray(np.clip(light,0,255).astype(np.uint8)).resize((w,h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(18))
    light_arr=np.asarray(light_img,dtype=np.float32)

    # 屏幕混合
    img=255-(255-base)*(255-light_arr)/255.0

    # 细微纹理：斜向柔光带
    band=Image.new('L',(w,h),0)
    d=ImageDraw.Draw(band)
    for i in range(3):
        x0=rng.randint(-w//3,w)
        d.polygon([(x0,0),(x0+w//4,0),(x0-w//4,h),(x0-w//2,h)], fill=rng.randint(10,26))
    band=band.filter(ImageFilter.GaussianBlur(90))
    b=np.asarray(band,dtype=np.float32)[...,None]/255.0
    img=img*(1-b*0.35)+b*0.35*255

    # 噪点（胶片颗粒）
    noise=np.random.default_rng(rng.randint(0,10**6)).normal(0,4.6,(h,w,1)).astype(np.float32)
    img=np.clip(img+noise,0,255)

    # 暗角
    vy,vx=np.mgrid[0:h,0:w].astype(np.float32)
    dx=(vx-w/2)/(w/2); dy=(vy-h/2)/(h/2)
    vig=np.clip(1-0.28*(dx*dx+dy*dy)**0.85,0.35,1)[...,None]
    img=img*vig

    im=Image.fromarray(np.clip(img,0,255).astype(np.uint8))
    p=os.path.join(OUT,key+'.jpg')
    im.save(p,'JPEG',quality=90,optimize=True,progressive=True)
    # 缩略图（选择器用）
    th=im.resize((132,286), Image.LANCZOS)
    th.save(os.path.join(OUT,key+'_thumb.jpg'),'JPEG',quality=74,optimize=True)
    return p, os.path.getsize(p), os.path.getsize(os.path.join(OUT,key+'_thumb.jpg'))

total=0
for s in SPECS:
    p,sz,tsz=make(s)
    total+=sz
    print(s[0],s[3],f'{sz/1024:.0f}KB thumb {tsz/1024:.1f}KB')
print('total MB', round(total/1048576,2))
PYEOF
fi
if [ -d walls ]; then
    rm -rf app/src/main/assets/walls
    mkdir -p app/src/main/assets/walls
    for f in walls/w*.jpg; do
        case "$f" in *_thumb.jpg) continue ;; esac
        [ -f "$f" ] && cp "$f" app/src/main/assets/walls/
    done
    echo "wallpapers: $(ls app/src/main/assets/walls | wc -l)"
fi

# 页面里前 8 款壁纸原本是内联 base64，打包时拆到 assets，页面只留缩略图，启动更快
python3 - <<'PYEOF'
import re, base64, os
src = open('index.html', encoding='utf-8').read()
outdir = 'app/src/main/assets/walls'
os.makedirs(outdir, exist_ok=True)
count = [0]
def repl(m):
    n, b64 = m.group(1), m.group(2)
    with open(os.path.join(outdir, 'w%s.jpg' % n), 'wb') as f:
        f.write(base64.b64decode(b64))
    count[0] += 1
    return '--w-img-w%s: var(--w-thumb-w%s);' % (n, n)
out = re.sub(r'--w-img-w(\d+): url\("data:image/jpeg;base64,([^"]+)"\)', repl, src)
with open('app/src/main/assets/index.html', 'w', encoding='utf-8') as f:
    f.write(out)
print('page %d KB, moved %d inline walls' % (len(out) // 1024, count[0]))
PYEOF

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
import android.webkit.WebViewClient;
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
    private String pendingJs = null;
    private final java.util.HashMap<String, String> assetB64Cache = new java.util.HashMap<>();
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
        webView.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                super.onPageFinished(view, url);
                // 从通知「记今天」进来时，页面加载完再拉起记账弹层
                if (pendingJs != null) {
                    String js = pendingJs;
                    pendingJs = null;
                    view.evaluateJavascript(js, null);
                }
            }
        });
        handleQuickIntent(getIntent());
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

        /** 把 assets 里的图片按 base64 交给页面（壁纸用），带缓存避免重复读盘 */
        @JavascriptInterface
        public String readAsset(String path) {
            if (path == null || path.length() == 0) return "";
            String key = path;
            if (assetB64Cache.containsKey(key)) return assetB64Cache.get(key);
            // 只留最近 3 张，避免翻遍 23 款壁纸后内存里堆几十 MB base64
            if (assetB64Cache.size() >= 3) {
                java.util.Iterator<String> it = assetB64Cache.keySet().iterator();
                if (it.hasNext()) { it.next(); it.remove(); }
            }
            InputStream is = null;
            try {
                is = getAssets().open(path);
                java.io.ByteArrayOutputStream bos = new java.io.ByteArrayOutputStream();
                byte[] buf = new byte[16384];
                int n;
                while ((n = is.read(buf)) > 0) bos.write(buf, 0, n);
                String b64 = android.util.Base64.encodeToString(bos.toByteArray(), android.util.Base64.NO_WRAP);
                assetB64Cache.put(key, b64);
                return b64;
            } catch (Exception e) {
                return "";
            } finally {
                try { if (is != null) is.close(); } catch (Exception ignore) {}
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
            notifySummaryCard(title, text, text, -1);
        }

        // 多行卡片式通知：标题 + 一行摘要 + 清单明细 + 可选目标进度条
        @JavascriptInterface
        public void notifySummaryCard(final String title, final String summary, final String body, final int progressPct) {
            if (!hasNotificationPermission()) return;
            setupChannels();
            try {
                Notification.Builder b;
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    b = new Notification.Builder(MainActivity.this, CH_STATUS);
                } else {
                    b = new Notification.Builder(MainActivity.this);
                }
                Notification.InboxStyle style = new Notification.InboxStyle();
                style.setBigContentTitle(title == null ? "安心工时" : title);
                if (summary != null && summary.length() > 0) style.setSummaryText(summary);
                if (body != null) {
                    String[] rows = body.split("\n");
                    for (int i = 0; i < rows.length; i++) {
                        String r = rows[i] == null ? "" : rows[i].trim();
                        if (r.length() > 0) style.addLine("· " + r);
                    }
                }
                b.setSmallIcon(R.drawable.ic_stat_anxin)
                 .setContentTitle(title == null ? "安心工时" : title)
                 .setContentText(summary == null ? "" : summary)
                 .setSubText("安心工时")
                 .setColor(0xFF2F6BFF)
                 .setStyle(style)
                 .setShowWhen(false)
                 .setOnlyAlertOnce(true)
                 .setOngoing(false)
                 .setAutoCancel(false)
                 .setVisibility(Notification.VISIBILITY_PUBLIC)
                 .setPriority(Notification.PRIORITY_LOW);
                if (progressPct >= 0) {
                    b.setProgress(100, Math.max(0, Math.min(100, progressPct)), false);
                }

                int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
                if (Build.VERSION.SDK_INT >= 23) piFlags |= PendingIntent.FLAG_IMMUTABLE;
                Intent open = new Intent(MainActivity.this, MainActivity.class);
                open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
                b.setContentIntent(PendingIntent.getActivity(MainActivity.this, 0, open, piFlags));

                // 通知右侧「记今天」按钮：展开即进入记账弹层
                Intent quick = new Intent(MainActivity.this, MainActivity.class);
                quick.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
                quick.putExtra("anxin_quick", "add");
                PendingIntent quickPi = PendingIntent.getActivity(MainActivity.this, 1003, quick, piFlags);
                b.addAction(new Notification.Action.Builder(R.drawable.ic_stat_anxin, "记今天", quickPi).build());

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

    private void handleQuickIntent(Intent it) {
        if (it == null) return;
        String q = it.getStringExtra("anxin_quick");
        if (q == null) return;
        it.removeExtra("anxin_quick");
        if ("add".equals(q)) pendingJs = "try{quickAdd(0)}catch(e){}";
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        handleQuickIntent(intent);
        if (webView != null && pendingJs != null) {
            String js = pendingJs;
            pendingJs = null;
            webView.evaluateJavascript(js, null);
        }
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
