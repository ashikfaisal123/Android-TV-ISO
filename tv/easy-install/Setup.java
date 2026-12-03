package org.androidtv.ssdsetup;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.view.Gravity;
import android.view.View;
import android.widget.*;

public class Setup extends Activity {
    private LinearLayout page;
    private String targets;
    static volatile String step = "waiting", selected = "";

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        setShowWhenLocked(true);
        setTurnScreenOn(true);
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        render(getIntent());
    }
    @Override public void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        render(intent);
    }
    private void title(String heading) {
        ScrollView scroll = new ScrollView(this);
        page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        int width = getResources().getDisplayMetrics().widthPixels;
        page.setPadding(width / 12, dp(38), width / 12, dp(38));
        scroll.setBackground(new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                new int[]{0xff102c36, 0xff101a2b, 0xff081016}));
        page.setGravity(Gravity.CENTER_VERTICAL);
        scroll.setFillViewport(true);
        scroll.addView(page);
        setContentView(scroll);
        TextView text = new TextView(this);
        text.setTextSize(30);
        text.setTextColor(Color.WHITE);
        text.setPadding(0, 0, 0, dp(16));
        text.setText(heading);
        page.addView(text);
    }
    private int dp(int size) {
        return Math.round(size * getResources().getDisplayMetrics().density);
    }
    private GradientDrawable panel(int fill, int border) {
        GradientDrawable background = new GradientDrawable();
        background.setColor(fill);
        background.setCornerRadius(dp(12));
        background.setStroke(dp(2), border);
        return background;
    }
    private Button button(String label, View.OnClickListener click) {
        Button button = new Button(this);
        button.setFocusableInTouchMode(true);
        StateListDrawable background = new StateListDrawable();
        background.addState(new int[]{android.R.attr.state_focused}, panel(0xff235667, 0xff8ae8e6));
        background.addState(new int[]{}, panel(0xc1253446, 0xff526779));
        button.setBackgroundTintList(null);
        button.setBackground(background);
        button.setTextColor(Color.WHITE);
        button.setTextSize(21);
        button.setMinHeight(dp(60));
        button.setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
        button.setPadding(dp(20), dp(8), dp(20), dp(8));
        button.setText(label);
        button.setAllCaps(false);
        button.setOnClickListener(click);
        LinearLayout.LayoutParams layout = new LinearLayout.LayoutParams(-1, -2);
        layout.bottomMargin = dp(10);
        page.addView(button, layout);
        return button;
    }
    private void render(Intent intent) {
        if (intent.hasExtra("percent")) {
            title("Installing Android TV 17");
            int percent = Math.max(0, Math.min(100, intent.getIntExtra("percent", 0)));
            ProgressBar bar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
            bar.setMax(100);
            bar.setProgress(percent);
            page.addView(bar);
            TextView status = new TextView(this);
            status.setTextSize(20);
            status.setText(percent + "%  •  " + intent.getStringExtra("phase"));
            page.addView(status);
            step = "progress";
            return;
        }
        if (intent.getBooleanExtra("complete", false)) {
            title("Android TV is installed");
            TextView text = new TextView(this);
            text.setTextSize(20);
            text.setText("Shut down, unplug the USB and start the mini PC to boot from its internal SSD.");
            page.addView(text);
            step = "complete";
            button("Shut down", v -> { step = "poweroff"; v.setEnabled(false); }).requestFocus();
            return;
        }
        if (intent.hasExtra("message")) {
            step = "status";
            title(intent.getStringExtra("message"));
            return;
        }
        targets = intent.getStringExtra("targets");
        if (targets == null) { title("Finding internal storage…"); return; }
        selected = "";
        choose();
    }
    private void choose() {
        step = "choose";
        title("Choose where to install Android TV");
        for (String row : targets.split(";")) {
            String[] target = row.split(",", -1);
            if (target.length < 3) continue;
            long gib = Long.parseLong(target[2]) / (1L << 30);
            String label = target[0] + "  •  " + gib + " GiB  •  " + target[1];
            boolean erase = target[0].startsWith("erase_");
            String display = erase ? "Erase and use entire SSD  •  " + target[0].substring(5)
                    + "  •  " + gib + " GiB" + (target.length > 3 ? "  " + target[3] : "") : label;
            Button b = button(display, v -> confirm(target[0], display));
            if (page.getChildCount() == 2) b.requestFocus();
        }
    }
    private void confirm(String partition, String label) {
        boolean erase = partition.startsWith("erase_");
        step = erase ? "eraseconfirm" : "confirm";
        title(erase ? "Review installation: erase this SSD?" : "Review installation on " + label);
        TextView detail = new TextView(this);
        detail.setTextSize(20);
        detail.setPadding(0, 0, 0, dp(16));
        detail.setText(erase ? label + "\nAll files and operating systems on this SSD will be deleted. The installer will create a GPT partition table, a 512 MiB EFI partition and an ext4 Android partition." : "Creates the AndroidTV folder and adds a UEFI boot entry. The partition will not be formatted.");
        page.addView(detail);
        if (erase) button("Go back", v -> choose()).requestFocus();
        Button install = button(erase ? "Erase SSD and install Android TV" : "Install Android TV", v -> {
            selected = partition;
            step = "approved";
            title("Installing Android TV… Keep the USB connected.");
        });
        if (!erase) {
            install.requestFocus();
            button("Choose another partition", v -> choose());
        }
    }
    @Override public void onBackPressed() {
        if ("confirm".equals(step) || "eraseconfirm".equals(step)) choose();
        else if ("choose".equals(step)) super.onBackPressed();
    }
}
