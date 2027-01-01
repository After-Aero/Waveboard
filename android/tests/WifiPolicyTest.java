package local.waveboard.wake;
public class WifiPolicyTest {
    public static void main(String[] args) {
        String good="12:34:56:78:9a:bd";
        assert WifiPolicy.permitted("Home",good,"Home",good);
        assert !WifiPolicy.permitted("Home","12:34:56:78:9a:be","Home",good);
        assert !WifiPolicy.permitted("Guest",good,"Home",good);
        assert !WifiPolicy.permitted("Home",good,null,null);
        assert !WifiPolicy.permitted("<unknown ssid>",good,"<unknown ssid>",good);
        assert !WifiPolicy.permitted("Home",null,"Home",good);
        assert !WifiPolicy.valid("Home","02:00:00:00:00:00");
        assert !WifiPolicy.valid("Home","00:00:00:00:00:00");
        System.out.println("Passed: allow one exact access point. Reject same name on another router, different name, missing permission and missing approval.");
    }
}
