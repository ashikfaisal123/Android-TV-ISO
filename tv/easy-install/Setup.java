package org.androidtv.ssdsetup;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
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
        page.setPadding(64, 40, 64, 40);
        page.setGravity(Gravity.CENTER_VERTICAL);
        scroll.setFillViewport(true);
        scroll.addView(page);
        setContentView(scroll);
        TextView text = new TextView(this);
        text.setTextSize(32);
        text.setText(heading);
        page.addView(text);
    }
    private Button button(String label, View.OnClickListener click) {
        Button button = new Button(this);
        button.setFocusableInTouchMode(true);
        button.setText(label);
        button.setAllCaps(false);
        button.setOnClickListener(click);
        page.addView(button);
        return button;
    }
    private void render(Intent intent) {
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
            if (target.length != 3) continue;
            long gib = Long.parseLong(target[2]) / (1L << 30);
            String label = target[0] + "  •  " + gib + " GiB  •  " + target[1];
            Button b = button(label, v -> confirm(target[0], label));
            if (page.getChildCount() == 2) b.requestFocus();
        }
    }
    private void confirm(String partition, String label) {
        step = "confirm";
        title("Install Android TV on " + label + "?");
        TextView detail = new TextView(this);
        detail.setText("Creates the AndroidTV folder and adds a UEFI boot entry. The partition will not be formatted.");
        page.addView(detail);
        button("Install Android TV", v -> {
            selected = partition;
            step = "approved";
            title("Installing Android TV… Keep the USB connected.");
        }).requestFocus();
        button("Choose another partition", v -> choose());
    }
    @Override public void onBackPressed() {
        if ("confirm".equals(step)) choose();
        else if ("choose".equals(step)) super.onBackPressed();
    }
}
