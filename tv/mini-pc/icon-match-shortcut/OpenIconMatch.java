package local.minipc.arciconmatch;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.widget.Toast;

public final class OpenIconMatch extends Activity {
    private static final Uri TOOL = Uri.parse("https://arc-icon-match.vartest-labo-6408.chatgpt.site/");

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        try {
            startActivity(new Intent().setClassName("local.minipc.arc", "com.omeda.arc.IconMatchActivity"));
        } catch (ActivityNotFoundException | SecurityException unavailable) {
            try {
                startActivity(new Intent(Intent.ACTION_VIEW, TOOL).addCategory(Intent.CATEGORY_BROWSABLE));
            } catch (ActivityNotFoundException error) {
                Toast.makeText(this, "A browser is needed to open Arc Icon Match.", Toast.LENGTH_LONG).show();
            }
        } finally {
            finish();
        }
    }
}
