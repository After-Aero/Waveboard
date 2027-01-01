package local.waveboard.wake;

final class WifiPolicy {
    static boolean valid(String name, String id) {
        return name != null && !name.isEmpty() && !name.equalsIgnoreCase("<unknown ssid>") &&
            id != null && id.matches("(?i)[0-9a-f]{2}(:[0-9a-f]{2}){5}") &&
            !"02:00:00:00:00:00".equals(id) && !"00:00:00:00:00:00".equals(id) &&
            !"ff:ff:ff:ff:ff:ff".equalsIgnoreCase(id);
    }
    static boolean permitted(String name, String id, String savedName, String savedId) {
        return valid(name,id) && name.equals(savedName) && id.equalsIgnoreCase(savedId);
    }
}
