package com.abandon.score;

import android.util.AtomicFile;
import android.util.Base64;
import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.file.Files;

final class LibraryStore {
    private final File root;

    LibraryStore(File filesDir) {
        root = new File(filesDir, "Library");
    }

    Object run(JSONObject args) throws Exception {
        mkdir(root);
        final File path = resolve(args.optString("path"));
        switch (args.getString("cmd")) {
            case "list": {
                JSONArray result = new JSONArray();
                for (File file : children(path)) {
                    if (file.getName().startsWith(".")) continue;
                    result.put(new JSONObject().put("name", file.getName())
                            .put("dir", file.isDirectory()).put("size", file.length())
                            .put("created", file.lastModified()));
                }
                return result;
            }
            case "tree": {
                JSONArray result = new JSONArray().put("");
                collectDirectories(root, result);
                return result;
            }
            case "read":
                return path.isFile() ? encode(Files.readAllBytes(path.toPath())) : JSONObject.NULL;
            case "write":
                write(path, decode(args));
                return true;
            case "mkdir":
                mkdir(path);
                return true;
            case "import": {
                String name = cleanName(args.getString("name"));
                int dot = name.lastIndexOf('.');
                String folder = dot > 0 ? cleanName(name.substring(0, dot)) : name;
                File file = new File(new File(resolve(args.optString("dir")), folder), name);
                write(file, decode(args));
                return relative(file);
            }
            case "rename":
                checkEntry(path);
                move(path, new File(path.getParentFile(), cleanName(args.getString("newName"))));
                return true;
            case "move":
                checkEntry(path);
                move(path, new File(resolve(args.optString("dest")), path.getName()));
                return true;
            case "delete":
                checkEntry(path);
                remove(path);
                return true;
            default:
                throw new IOException("未知的资料库操作");
        }
    }

    void saveRecording(String path, byte[] wav) throws IOException {
        write(resolve(path), wav);
    }

    private File resolve(String path) throws IOException {
        File file = new File(root, path).getCanonicalFile();
        String base = root.getCanonicalPath();
        if (!file.getPath().equals(base) && !file.getPath().startsWith(base + File.separator)) {
            throw new IOException("路径无效");
        }
        return file;
    }

    private String relative(File file) {
        return root.toPath().relativize(file.toPath()).toString();
    }

    private void checkEntry(File path) throws IOException {
        if (path.equals(resolve(""))) throw new IOException("无法修改资料库根目录");
    }

    private static File[] children(File folder) throws IOException {
        File[] files = folder.listFiles();
        if (files == null) throw new IOException("无法读取文件夹");
        return files;
    }

    private void collectDirectories(File folder, JSONArray result) throws IOException {
        for (File file : children(folder)) {
            if (file.isDirectory() && !file.getName().startsWith(".")) {
                result.put(relative(file));
                collectDirectories(file, result);
            }
        }
    }

    private static void remove(File file) throws IOException {
        if (file.isDirectory()) {
            for (File child : children(file)) remove(child);
        }
        Files.delete(file.toPath());
    }

    private static void move(File source, File target) throws IOException {
        if (target.toPath().startsWith(source.toPath())) throw new IOException("无法移动到自身");
        if (target.exists()) throw new IOException("目标位置已有同名项目");
        Files.move(source.toPath(), target.toPath());
    }

    private static void mkdir(File dir) throws IOException {
        if (!dir.isDirectory() && !dir.mkdirs() && !dir.isDirectory()) {
            throw new IOException("无法创建文件夹");
        }
    }

    private static void write(File file, byte[] data) throws IOException {
        if (file.isDirectory()) throw new IOException("目标是文件夹");
        mkdir(file.getParentFile());
        AtomicFile atomic = new AtomicFile(file);
        FileOutputStream output = atomic.startWrite();
        try {
            output.write(data);
            atomic.finishWrite(output);
        } catch (IOException error) {
            atomic.failWrite(output);
            throw error;
        }
    }

    static String cleanName(String name) throws IOException {
        String clean = name.trim().replace('/', '_').replace('\\', '_').replace(':', '_');
        if (clean.isEmpty() || clean.equals(".") || clean.equals("..")) throw new IOException("文件名无效");
        return clean;
    }

    static byte[] decode(JSONObject args) throws Exception {
        return Base64.decode(args.getString("data"), Base64.DEFAULT);
    }

    static String encode(byte[] bytes) {
        return Base64.encodeToString(bytes, Base64.NO_WRAP);
    }
}
