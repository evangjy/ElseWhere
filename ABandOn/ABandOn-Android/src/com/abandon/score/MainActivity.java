package com.abandon.score;

import android.Manifest;
import android.app.Activity;
import android.content.ClipData;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.OpenableColumns;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.webkit.MimeTypeMap;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.Toast;
import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.util.Collections;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public final class MainActivity extends Activity {
    private static final String HOST = "appassets.androidplatform.net";
    private static final int OPEN = 1;
    private static final int SAVE = 2;
    private static final int MIC = 3;
    private final ExecutorService io = Executors.newSingleThreadExecutor();
    private WebView web;
    private LibraryStore library;
    private Recorder recorder;
    private JSONObject micRequest;
    private byte[] pendingSave;
    private long messageId;
    private boolean destroyed;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        library = new LibraryStore(getFilesDir());
        recorder = new Recorder(this, library, level -> call("recLevel", new JSONArray().put(Double.valueOf(level))));
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.rgb(22, 27, 38));
        if (Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener((view, received) -> {
                Insets insets = received.getInsets(WindowInsets.Type.systemBars()
                        | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                view.setPadding(insets.left, insets.top, insets.right, insets.bottom);
                return WindowInsets.CONSUMED;
            });
        }
        web = new WebView(this);
        web.setBackgroundColor(Color.rgb(22, 27, 38));
        WebSettings settings = web.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMediaPlaybackRequiresUserGesture(false);
        settings.setSupportZoom(false);
        web.addJavascriptInterface(new Bridge(), "hostBridge");
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return !isAsset(request.getUrl());
            }

            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                Uri uri = request.getUrl();
                if (isAsset(uri)) {
                    String path = uri.getPath().substring(1);
                    try {
                        String type = mime(path);
                        String encoding = type.startsWith("text/") || type.equals("application/javascript")
                                ? "UTF-8" : null;
                        return new WebResourceResponse(type, encoding, getAssets().open(path));
                    } catch (IOException ignored) {
                        // Missing assets should fail locally.
                    }
                }
                return new WebResourceResponse("text/plain", "UTF-8", 404, "Not Found",
                        Collections.emptyMap(), new ByteArrayInputStream(new byte[0]));
            }
        });
        root.addView(web, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
        web.loadUrl("https://" + HOST + "/index.html");
    }

    private static boolean isAsset(Uri uri) {
        String path = uri.getPath();
        return "https".equals(uri.getScheme()) && HOST.equals(uri.getAuthority()) && path != null
                && path.length() > 1 && !uri.getPathSegments().contains("..") && !path.contains("\\");
    }

    static String mime(String name) {
        if (name == null) return "application/octet-stream";
        String extension = name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
        switch (extension) {
            case "js": return "application/javascript";
            case "sf2": return "application/octet-stream";
            case "woff2": return "font/woff2";
            case "woff": return "font/woff";
            case "wav": return "audio/wav";
            default:
                String result = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension);
                return result != null ? result : "application/octet-stream";
        }
    }

    public final class Bridge {
        @JavascriptInterface public void postMessage(String raw) {
            runOnUiThread(() -> {
                if (destroyed) return;
                try {
                    JSONObject msg = new JSONObject(raw);
                    switch (msg.optString("op")) {
                        case "lib": execute(msg, false); break;
                        case "rec": record(msg); break;
                        case "open": openDocument(); break;
                        case "save": io.execute(() -> prepareExport(msg, false)); break;
                        case "share": io.execute(() -> prepareExport(msg, true)); break;
                        default: break;
                    }
                } catch (Exception error) {
                    report(error);
                }
            });
        }
    }

    private void execute(JSONObject msg, boolean recording) {
        io.execute(() -> {
            try {
                reply(msg, recording ? recorder.run(msg) : library.run(msg));
            } catch (Exception error) {
                fail(msg, errorMessage(error));
            }
        });
    }

    private void record(JSONObject msg) {
        String command = msg.optString("cmd");
        boolean needsMic = command.equals("start") || (command.equals("meter") && msg.optBoolean("on"));
        if (!needsMic || checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            execute(msg, true);
        } else if (!command.equals("start")) {
            reply(msg, true);
        } else if (micRequest == null) {
            micRequest = msg;
            requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, MIC);
        } else {
            fail(msg, "正在请求录音权限");
        }
    }

    @Override public void onRequestPermissionsResult(int request, String[] permissions, int[] grants) {
        super.onRequestPermissionsResult(request, permissions, grants);
        if (request != MIC || micRequest == null) return;
        JSONObject msg = micRequest;
        micRequest = null;
        if (grants.length > 0 && grants[0] == PackageManager.PERMISSION_GRANTED) execute(msg, true);
        else fail(msg, "未授予麦克风权限");
    }

    private void openDocument() {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
        startActivityForResult(intent, OPEN);
    }

    private void prepareExport(JSONObject msg, boolean share) {
        try {
            String name = LibraryStore.cleanName(msg.getString("name"));
            byte[] bytes = LibraryStore.decode(msg);
            if (share) {
                String key = UUID.randomUUID().toString();
                File folder = new File(new File(getCacheDir(), "share"), key);
                if (!folder.mkdirs()) throw new IOException("无法创建分享目录");
                Files.write(new File(folder, name).toPath(), bytes);
                Uri uri = new Uri.Builder().scheme("content").authority(getPackageName() + ".share")
                        .appendPath(key).appendPath(name).build();
                Intent intent = new Intent(Intent.ACTION_SEND).setType(mime(name)).putExtra(Intent.EXTRA_STREAM, uri)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                intent.setClipData(ClipData.newRawUri(name, uri));
                runOnUiThread(() -> {
                    if (!destroyed) startActivity(Intent.createChooser(intent, null));
                });
            } else {
                runOnUiThread(() -> {
                    if (destroyed) return;
                    if (pendingSave != null) {
                        report(new IOException("请先完成当前导出"));
                        return;
                    }
                    Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(mime(name)).putExtra(Intent.EXTRA_TITLE, name);
                    try {
                        pendingSave = bytes;
                        startActivityForResult(intent, SAVE);
                    } catch (RuntimeException error) {
                        pendingSave = null;
                        report(error);
                    }
                });
            }
        } catch (Exception error) {
            report(error);
        }
    }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        Uri uri = result == RESULT_OK && data != null ? data.getData() : null;
        if (request == SAVE) {
            byte[] bytes = pendingSave;
            pendingSave = null;
            if (uri != null && bytes != null) io.execute(() -> {
                try (OutputStream output = getContentResolver().openOutputStream(uri, "wt")) {
                    if (output == null) throw new IOException("无法创建导出文件");
                    output.write(bytes);
                } catch (Exception error) {
                    report(error);
                }
            });
        } else if (request == OPEN && uri != null) {
            io.execute(() -> {
                try (InputStream input = getContentResolver().openInputStream(uri)) {
                    if (input == null) throw new IOException("无法打开文件");
                    ByteArrayOutputStream bytes = new ByteArrayOutputStream();
                    byte[] buffer = new byte[8192];
                    for (int n; (n = input.read(buffer)) != -1; ) bytes.write(buffer, 0, n);
                    call("onOpen", new JSONArray().put(displayName(uri)).put(LibraryStore.encode(bytes.toByteArray())));
                } catch (Exception error) {
                    report(error);
                }
            });
        }
    }

    private String displayName(Uri uri) throws IOException {
        try (Cursor result = getContentResolver().query(uri, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null)) {
            if (result != null && result.moveToFirst() && !result.isNull(0)) return result.getString(0);
        }
        if (uri.getLastPathSegment() != null) return uri.getLastPathSegment();
        throw new IOException("无法读取文件名");
    }

    private void reply(JSONObject msg, Object value) {
        try {
            call("libResult", new JSONArray().put(msg.optInt("cb")).put(new JSONObject().put("v", value)));
        } catch (Exception error) {
            report(error);
        }
    }

    private void fail(JSONObject msg, String message) {
        reply(msg, new JSONObject(Collections.singletonMap("err", message)));
    }

    private void call(String function, JSONArray arguments) {
        String json = arguments.toString();
        runOnUiThread(() -> {
            if (destroyed) return;
            String fn = "window." + function;
            int chunk = 96 * 1024;
            if (json.length() <= chunk) {
                web.evaluateJavascript(fn + "&&" + fn + "(...JSON.parse(" + JSONObject.quote(json) + "))", null);
                return;
            }
            String slot = "window.__androidMessage" + (++messageId);
            web.evaluateJavascript(slot + "=[]", null);
            for (int start = 0; start < json.length(); ) {
                int end = Math.min(start + chunk, json.length());
                if (end < json.length() && Character.isHighSurrogate(json.charAt(end - 1))) end--;
                web.evaluateJavascript(slot + ".push(" + JSONObject.quote(json.substring(start, end)) + ")", null);
                start = end;
            }
            web.evaluateJavascript("(()=>{const a=JSON.parse(" + slot + ".join(''));delete " + slot
                    + ";if(" + fn + ")" + fn + "(...a)})()", null);
        });
    }

    private static String errorMessage(Exception error) {
        return error.getMessage() != null ? error.getMessage() : error.getClass().getSimpleName();
    }

    private void report(Exception error) {
        runOnUiThread(() -> {
            if (!destroyed) Toast.makeText(this, errorMessage(error), Toast.LENGTH_LONG).show();
        });
    }

    @Override public void onBackPressed() {
        web.evaluateJavascript("if(document.querySelector('#home.show'))'home';else{document.getElementById('home-t').click();'score'}",
                result -> { if ("\"home\"".equals(result)) super.onBackPressed(); });
    }

    @Override protected void onDestroy() {
        destroyed = true;
        io.execute(() -> {
            try {
                recorder.close();
            } catch (InterruptedException error) {
                Thread.currentThread().interrupt();
            }
        });
        io.shutdown();
        web.destroy();
        super.onDestroy();
    }
}
