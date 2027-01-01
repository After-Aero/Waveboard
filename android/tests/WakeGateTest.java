package local.waveboard.wake;
public class WakeGateTest {
    public static void main(String[] args) {
        WakeGate g = new WakeGate();
        assert !g.shouldRequest(true,true,true,true,true);
        g.changed(true,true,0);
        g.sleep(100);
        g.changed(false,false,110);
        assert !g.shouldRequest(false,true,true,true,false);
        g.wake();
        assert !g.shouldRequest(true,false,true,true,false);
        assert !g.shouldRequest(true,true,false,true,false);
        assert !g.shouldRequest(true,true,true,false,false);
        assert g.shouldRequest(true,true,true,true,false);
        assert !g.shouldRequest(true,true,true,true,false);
        g.changed(true,true,300);
        g.changed(false,true,400);
        g.sleep(430);
        g.wake();
        assert g.shouldRequest(true,true,true,true,false);
        g.changed(true,true,500);
        g.changed(false,true,600);
        g.sleep(9000);
        g.wake();
        assert !g.shouldRequest(true,true,true,true,false);
        g.retry();
        assert g.shouldRequest(true,true,true,true,false);
        WakeGate roam = new WakeGate();
        roam.changed(true, true, 0);
        roam.sleep(100);
        roam.changed(false, false, 300);
        roam.wake();
        roam.settle(1000);
        String approved = "12:34:56:78:9a:bd";
        String initial = "12:34:56:78:9a:be";
        int writes = 0;
        long at = 2600;
        // Simulate the tablet keeping one Android Network through an 8s radio change.
        for (int n=0; n<30; n++) {
            boolean ok = WifiPolicy.permitted("Home",at<9000 ? initial : approved,"Home",approved);
            if (ok && roam.shouldRequest(true,true,true,true,false)) writes++;
            else if (!ok) assert roam.waiting();
            long wait = roam.nextCheck(at);
            if (wait==0) break;
            at += wait;
        }
        assert writes == 1 && at >= 9000 && at < 11000;
        assert !roam.shouldRequest(true,true,true,true,false);
        roam.sleep(20000);
        roam.wake();
        roam.settle(30000);
        assert roam.nextCheck(34000)>0 && roam.nextCheck(90000)==0;
        roam.sleep(35000);
        assert roam.nextCheck(36000)==0;
        System.out.println("Passed: delayed band change, only one request after the exact match, time limit and sleep cancellation.");
        System.out.println("Passed: no request while asleep, locked, offline, USB debugging disabled, already on, or after manual disable. One request per wake.");
    }
}
