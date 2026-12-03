package org.androidtv.ssdsetup;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.view.View;
import android.widget.*;

public class TvSettings extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setBackground(new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                new int[]{0xff102c36, 0xff101a2b, 0xff081016}));
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        int inset = getResources().getDisplayMetrics().widthPixels / 12;
        page.setPadding(inset, dp(32), inset, dp(32));
        scroll.addView(page);
        setContentView(scroll);
        TextView heading = new TextView(this);
        heading.setText("TV settings");
        heading.setTextSize(30);
        heading.setTextColor(Color.WHITE);
        heading.setPadding(0, 0, 0, dp(16));
        page.addView(heading);
        add(page, "Network and Wi-Fi", Settings.ACTION_WIFI_SETTINGS);
        add(page, "Display", Settings.ACTION_DISPLAY_SETTINGS);
        add(page, "Sound", Settings.ACTION_SOUND_SETTINGS);
        add(page, "Bluetooth and accessories", Settings.ACTION_BLUETOOTH_SETTINGS);
        add(page, "Choose Home launcher", Settings.ACTION_HOME_SETTINGS);
        add(page, "Accessibility", Settings.ACTION_ACCESSIBILITY_SETTINGS);
        add(page, "Storage", Settings.ACTION_INTERNAL_STORAGE_SETTINGS);
        add(page, "Apps", Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS);
        add(page, "All Android settings", Settings.ACTION_SETTINGS);
        page.getChildAt(1).requestFocus();
    }
    private int dp(int size) { return Math.round(size * getResources().getDisplayMetrics().density); }
    private void add(LinearLayout page, String label, String action) {
        Button b = new Button(this);
        b.setFocusableInTouchMode(true);
        b.setText(label);
        b.setAllCaps(false);
        b.setTextSize(21);
        b.setTextColor(Color.WHITE);
        b.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        b.setPadding(dp(20), dp(8), dp(20), dp(8));
        StateListDrawable bg = new StateListDrawable();
        for (boolean focused : new boolean[]{true,false}) {
            GradientDrawable shape = new GradientDrawable();
            shape.setColor(focused ? 0xff235667 : 0xc1253446);
            shape.setCornerRadius(dp(12));
            shape.setStroke(dp(2), focused ? 0xff8ae8e6 : 0xff526779);
            bg.addState(focused ? new int[]{android.R.attr.state_focused} : new int[]{}, shape);
        }
        b.setBackgroundTintList(null);
        b.setBackground(bg);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, dp(58));
        lp.bottomMargin = dp(8);
        page.addView(b, lp);
        b.setOnClickListener(v -> {
            try { startActivity(new Intent(action)); }
            catch (ActivityNotFoundException e) { startActivity(new Intent(Settings.ACTION_SETTINGS)); }
        });
    }
}
