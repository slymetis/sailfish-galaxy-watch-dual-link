package local.btbond;
import android.app.Activity;
import android.bluetooth.*;
import android.content.*;
import android.os.*;
import android.util.Log;
public class MainActivity extends Activity {
  BluetoothDevice d; Handler h = new Handler(Looper.getMainLooper()); int tries = 0;
  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    String addr = getIntent().getStringExtra("addr");
    if (addr == null) { Log.e("BtBond", "missing extra: addr"); finish(); return; }
    final String pin = getIntent().getStringExtra("pin") != null ? getIntent().getStringExtra("pin") : "0000";
    try {
      BluetoothAdapter a = ((BluetoothManager) getSystemService(BLUETOOTH_SERVICE)).getAdapter();
      a.cancelDiscovery();
      d = a.getRemoteDevice(addr);
      IntentFilter f = new IntentFilter(BluetoothDevice.ACTION_PAIRING_REQUEST);
      f.addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED);
      f.setPriority(1000);
      registerReceiver(new BroadcastReceiver() { public void onReceive(Context c, Intent i) {
        Log.i("BtBond", "rx " + i.getAction() + " variant=" + i.getIntExtra(BluetoothDevice.EXTRA_PAIRING_VARIANT, -1)
          + " key=" + i.getIntExtra(BluetoothDevice.EXTRA_PAIRING_KEY, -1) + " bond=" + i.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, -1));
      }}, f, Context.RECEIVER_EXPORTED);
      Log.i("BtBond", "type=" + d.getType() + " bondState=" + d.getBondState());
      Log.i("BtBond", "createBond returned " + d.createBond());
      Runnable r = new Runnable() { public void run() {
        tries++;
        boolean ok = false;
        try { ok = d.setPin(pin.getBytes()); } catch (Throwable t) { Log.e("BtBond", "setPin", t); }
        Log.i("BtBond", "setPin try " + tries + " -> " + ok + " bond=" + d.getBondState());
        if (!ok && tries < 20 && d.getBondState() == BluetoothDevice.BOND_BONDING) h.postDelayed(this, 500);
      }};
      h.postDelayed(r, 1500);
      h.postDelayed(new Runnable() { public void run() { Log.i("BtBond", "final bond=" + d.getBondState()); finish(); }}, 60000);
    } catch (Throwable t) { Log.e("BtBond", "failed", t); finish(); }
  }
}
