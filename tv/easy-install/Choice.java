package org.androidtv.ssdsetup;
import android.content.*;
import android.database.Cursor;
import android.net.Uri;
import android.os.*;

public class Choice extends ContentProvider {
    @Override public boolean onCreate() { return true; }
    @Override public Bundle call(String method, String arg, Bundle extras) {
        if (Binder.getCallingUid() != 0 || !"state".equals(method)) throw new SecurityException();
        Bundle result = new Bundle();
        result.putString("state", Setup.step + ":" + Setup.selected);
        return result;
    }
    public Cursor query(Uri u,String[] p,String s,String[] a,String o){throw new UnsupportedOperationException();}
    public String getType(Uri u){return null;}
    public Uri insert(Uri u,ContentValues v){throw new UnsupportedOperationException();}
    public int delete(Uri u,String s,String[] a){throw new UnsupportedOperationException();}
    public int update(Uri u,ContentValues v,String s,String[] a){throw new UnsupportedOperationException();}
}
