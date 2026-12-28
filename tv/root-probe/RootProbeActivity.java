package local.minipc.rootprobe;

import android.app.Activity;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;
import android.widget.TextView;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;

/** Disposable CI app: no permissions, shared UID, debugging or privileged installation. */
public final class RootProbeActivity extends Activity {
    private static final String TAG = "TVRootProbe";

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        final String phase = getIntent().getStringExtra("phase");
        final int uid = Process.myUid();
        final TextView view = new TextView(this);
        view.setText("ISO Root Probe");
        view.setTextSize(28);
        view.setPadding(30, 30, 30, 30);
        setContentView(view);
        if (!("before".equals(phase) || "approve".equals(phase) || "reboot".equals(phase))) {
            finish();
            return;
        }
        new Thread(() -> {
            String result = "failed";
            int appId = uid % 100000;
            if (appId < 10000 || appId > 19999) {
                report(view, phase, uid, "not-ordinary-app");
                return;
            }
            try {
                java.lang.Process child = new ProcessBuilder("su", "-c", "id")
                        .redirectErrorStream(true).start();
                if (!child.waitFor(70, TimeUnit.SECONDS)) {
                    child.destroyForcibly();
                    result = "timeout";
                } else {
                    ByteArrayOutputStream bytes = new ByteArrayOutputStream();
                    try (InputStream input = child.getInputStream()) {
                        byte[] buffer = new byte[1024];
                        int count;
                        while ((count = input.read(buffer)) != -1) {
                            bytes.write(buffer, 0, count);
                            if (bytes.size() > 16384) throw new java.io.IOException("Unexpected output size");
                        }
                    }
                    String output = new String(bytes.toByteArray(), StandardCharsets.UTF_8);
                    if (child.exitValue() == 0 && output.matches("(?s).*\\buid=0\\(root\\).*")) {
                        result = "uid0";
                    } else {
                        result = "denied";
                    }
                }
            } catch (java.io.IOException unavailable) {
                result = "unavailable";
            } catch (InterruptedException interrupted) {
                Thread.currentThread().interrupt();
            }
            report(view, phase, uid, result);
        }, "ordinary-app-su").start();
    }

    private void report(TextView view, String phase, int uid, String result) {
        String line = "TVROOTPROBE phase=" + phase + " app_uid=" + uid + " result=" + result;
        Log.i(TAG, line);
        runOnUiThread(() -> view.setText(line));
    }
}
