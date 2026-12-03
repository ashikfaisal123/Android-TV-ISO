"""Write the initial AndroidX Preferences DataStore for Monet 1.1.6."""
import sys

settings = {
    "theme_mode": "DARK",
    "background_style": "NOCTIS",
    "menu_glass_style": "CLEAR",
    "glass_clear_surfaces": "TOP_BAR,WIDGETS,FAVORITES,ALL_APPS,TILES",
    "surface_glass_style": "CLEAR",
    "show_favorites_background": "true",
    "favorites_background_opacity": "52",
    "all_apps_background_opacity": "62",
    "widget_background_opacity": "52",
    "compact_top_bar_background_opacity": "60",
    "icon_pack_package": "dev.projectivy.blueprint.app",
}


def field(number, data):
    """Encode a length-delimited protobuf field."""
    size = len(data)
    prefix = bytearray([number << 3 | 2])
    while size >= 128:
        prefix.append(size & 127 | 128)
        size >>= 7
    prefix.append(size)
    return prefix + data


# PreferenceMap.preferences (1) maps names to Value.string (5).
for key, value in settings.items():
    entry = field(1, key.encode()) + field(2, field(5, value.encode()))
    sys.stdout.buffer.write(field(1, entry))
