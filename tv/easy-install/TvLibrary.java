package org.androidtv.ssdsetup;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.*;
import android.content.pm.*;
import android.graphics.Color;
import android.graphics.drawable.*;
import android.os.Bundle;
import android.view.*;
import android.widget.*;
import java.text.Collator;
import java.util.*;

public class TvLibrary extends Activity {
    private LinearLayout rows;
    private TvIconPack projectivy, minimalist;
    private int matched;
    private String focusKey;
    private Set<String> favorites;

    @Override protected void onResume() {
        super.onResume();
        projectivy = new TvIconPack(this, "dev.projectivy.blueprint.app");
        minimalist = new TvIconPack(this, "com.hqnscl.minimalist.app");
        drawLibrary();
    }
    private int dp(int n) { return Math.round(n * getResources().getDisplayMetrics().density); }
    private void drawLibrary() {
        matched = 0;
        favorites = new HashSet<>(getPreferences(0).getStringSet("favorites", Collections.emptySet()));
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN |
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        ScrollView scroll = new ScrollView(this);
        scroll.setBackground(new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                new int[]{0xff102c36, 0xff101a2b, 0xff081016}));
        rows = new LinearLayout(this);
        rows.setOrientation(LinearLayout.VERTICAL);
        rows.setPadding(dp(40), dp(24), dp(40), dp(28));
        scroll.addView(rows);
        setContentView(scroll);

        Map<String,ResolveInfo> apps = new LinkedHashMap<>();
        PackageManager pm = getPackageManager();
        for (String category : new String[]{Intent.CATEGORY_LEANBACK_LAUNCHER, Intent.CATEGORY_LAUNCHER}) {
            Intent query = new Intent(Intent.ACTION_MAIN).addCategory(category);
            for (ResolveInfo app : pm.queryIntentActivities(query, 0)) {
                if (app.activityInfo.name.equals(getClass().getName())) continue;
                apps.putIfAbsent(app.activityInfo.packageName, app);
            }
        }
        List<ResolveInfo> sorted = new ArrayList<>(apps.values());
        sorted.sort((a,b) -> Collator.getInstance().compare(a.loadLabel(pm).toString(), b.loadLabel(pm).toString()));
        List<ResolveInfo> pinned = new ArrayList<>();
        for (ResolveInfo app : sorted) if (favorites.contains(app.activityInfo.packageName)) pinned.add(app);
        heading("TV library", 32);
        if (!pinned.isEmpty()) shelf("Favorites", pinned);
        shelf("All apps", sorted);
        android.util.Log.i("TvIcons", "Projectivy matches=" + matched);
    }
    private void heading(String title, int size) {
        TextView t = new TextView(this);
        t.setText(title);
        t.setTextColor(Color.WHITE);
        t.setTextSize(size);
        t.setPadding(0, dp(8), 0, dp(8));
        rows.addView(t);
    }
    private void shelf(String title, List<ResolveInfo> apps) {
        heading(title, 20);
        HorizontalScrollView scroller = new HorizontalScrollView(this);
        scroller.setHorizontalScrollBarEnabled(false);
        LinearLayout shelf = new LinearLayout(this);
        scroller.addView(shelf);
        rows.addView(scroller);
        PackageManager pm = getPackageManager();
        for (ResolveInfo app : apps) {
            String pkg = app.activityInfo.packageName;
            String label = app.loadLabel(pm).toString();
            String key = title + ":" + pkg;
            Button tile = new Button(this);
            tile.setText(label);
            tile.setAllCaps(false);
            tile.setTextSize(16);
            tile.setMaxLines(2);
            tile.setFocusableInTouchMode(true);
            tile.setTextColor(Color.WHITE);
            ComponentName component = new ComponentName(pkg,app.activityInfo.name);
            Drawable icon = projectivy.find(component);
            if (icon != null) matched++;
            if (icon == null) icon = minimalist.find(component);
            if (icon == null) {
                int id = app.activityInfo.getIconResource();
                try {
                    if (id != 0) icon = pm.getResourcesForApplication(pkg)
                            .getDrawableForDensity(id, android.util.DisplayMetrics.DENSITY_XXXHIGH, null);
                } catch (PackageManager.NameNotFoundException | android.content.res.Resources.NotFoundException ignored) {}
            }
            if (icon == null) icon = app.loadIcon(pm);
            if (icon instanceof BitmapDrawable) ((BitmapDrawable)icon).setFilterBitmap(true);
            int iw = Math.max(1, icon.getIntrinsicWidth()), ih = Math.max(1, icon.getIntrinsicHeight());
            float scale = Math.min((float)dp(136)/iw, (float)dp(64)/ih);
            icon.setBounds(0,0,Math.max(1,Math.round(iw*scale)),Math.max(1,Math.round(ih*scale)));
            tile.setCompoundDrawables(null,icon,null,null);
            tile.setPadding(dp(8),dp(10),dp(8),dp(4));
            StateListDrawable bg = new StateListDrawable();
            for (boolean active : new boolean[]{true,false}) {
                GradientDrawable panel = new GradientDrawable();
                panel.setColor(active ? 0xff235667 : 0xc1253446);
                panel.setCornerRadius(dp(12));
                panel.setStroke(dp(2), active ? 0xff8ae8e6 : 0xff526779);
                bg.addState(active ? new int[]{android.R.attr.state_focused} : new int[]{}, panel);
            }
            tile.setBackgroundTintList(null);
            tile.setBackground(bg);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(172),dp(131));
            lp.rightMargin=dp(10);
            shelf.addView(tile,lp);
            tile.setOnClickListener(v -> {
                focusKey=key;
                try { startActivity(Intent.makeMainActivity(new ComponentName(pkg,app.activityInfo.name))); }
                catch (ActivityNotFoundException | SecurityException e) { Toast.makeText(this,"Could not open " + label,Toast.LENGTH_SHORT).show(); }
            });
            tile.setOnLongClickListener(v -> {
                boolean pinned=favorites.contains(pkg);
                new AlertDialog.Builder(this).setTitle(label)
                    .setItems(new String[]{pinned ? "Remove from favorites" : "Add to favorites"}, (d,w) -> {
                        if (pinned) favorites.remove(pkg); else favorites.add(pkg);
                        getPreferences(0).edit().putStringSet("favorites",new HashSet<>(favorites)).apply();
                        focusKey="All apps:" + pkg;
                        drawLibrary();
                    }).show();
                return true;
            });
            tile.setOnKeyListener((v,code,event) -> {
                if (code != KeyEvent.KEYCODE_MENU) return false;
                if (event.getAction()==KeyEvent.ACTION_UP) tile.performLongClick();
                return true;
            });
            if (key.equals(focusKey)) tile.requestFocus();
        }
    }
}
