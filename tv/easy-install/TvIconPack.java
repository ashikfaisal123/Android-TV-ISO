package org.androidtv.ssdsetup;

import android.content.ComponentName;
import android.content.Context;
import android.content.pm.*;
import android.content.res.Resources;
import android.content.res.XmlResourceParser;
import android.graphics.drawable.Drawable;
import android.util.DisplayMetrics;
import android.util.Log;
import org.xmlpull.v1.XmlPullParser;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

final class TvIconPack {
    private final String pkg;
    private Resources resources;
    private final Map<String,String> exact = new HashMap<>();
    private final Map<String,String> byPackage = new HashMap<>();
    private final Set<String> ambiguous = new HashSet<>();

    TvIconPack(Context context, String pkg) {
        this.pkg = pkg;
        try {
            resources = context.getPackageManager().getResourcesForApplication(pkg);
            int id = resources.getIdentifier("appfilter", "xml", pkg);
            if (id == 0) return;
            try (XmlResourceParser xml = resources.getXml(id)) {
                while (xml.next() != XmlPullParser.END_DOCUMENT) {
                    if (xml.getEventType() != XmlPullParser.START_TAG || !"item".equals(xml.getName())) continue;
                    String component = xml.getAttributeValue(null, "component");
                    String art = xml.getAttributeValue(null, "drawable");
                    if (component == null || !component.startsWith("ComponentInfo{") || !component.endsWith("}") || art == null || art.isEmpty()) continue;
                    String key = component.substring(14, component.length()-1);
                    ComponentName name = ComponentName.unflattenFromString(key);
                    if (name == null || name.getPackageName().isEmpty()) continue;
                    exact.putIfAbsent(name.flattenToString(), art);
                    String previous = byPackage.putIfAbsent(name.getPackageName(), art);
                    if (previous != null && !previous.equals(art)) ambiguous.add(name.getPackageName());
                }
            }
        } catch (Exception e) {
            Log.i("TvIcons", "Could not load " + pkg, e);
        }
    }

    Drawable find(ComponentName activity) {
        if (resources == null) return null;
        String art = exact.get(activity.flattenToString());
        String app = activity.getPackageName();
        if (art == null) art = exact.get(app + "/");
        if (art == null && !ambiguous.contains(app)) art = byPackage.get(app);
        if (art == null) return null;
        int id = resources.getIdentifier(art, "drawable", pkg);
        if (id == 0) return null;
        try {
            return resources.getDrawableForDensity(id, DisplayMetrics.DENSITY_XXXHIGH, null);
        } catch (Resources.NotFoundException e) { return null; }
    }
}
