package sarathi.phone;

import android.content.*;

/** Comes back after a restart, if you've set it up. */
public class Boot extends BroadcastReceiver { @Override public void onReceive(Context c, Intent i) { if (new java.io.File(c.getFilesDir(), "account.json").exists()) Body.start(c); } }
