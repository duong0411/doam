# doam

Smart Farm — đo ẩm đất ESP8266 + app điều khiển bơm.

## Firmware (SmartFarm_ESP8266)

- OLED 0.96 SDA=D2 SCL=D1
- Cảm biến đất A0 (hiển thị %)
- Relay D5 jumper LOW (boot im lặng)
- WiFi portal AP `SmartFarm` → http://192.168.4.1
- MQTT Chip ID: `8266`
- AUTO: ngưỡng % bật/tắt bơm từ app
- MANUAL: bật/tắt bơm tay từ app

## App (mobile)

Flutter app **SmartFarm Đất** — Chip ID mặc định `8266`.

```bash
cd mobile
flutter pub get
flutter run
# hoặc
flutter build apk --release
```
