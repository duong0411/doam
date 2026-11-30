# doam

App + firmware **độ ẩm đất ESP8266** — điều khiển bơm tưới (AUTO / MANUAL).

Repo riêng: [github.com/duong0411/doam](https://github.com/duong0411/doam)

## Cấu trúc

| Thư mục | Mô tả |
|---------|--------|
| `SmartFarm_ESP8266/` | Firmware ESP8266 (OLED, đất A0, relay D5 jumper HIGH, WiFi portal, MQTT) |
| `mobile/` | App Flutter **SmartFarm Đất** (Chip ID `8266`) |
| `.github/workflows/release.yml` | Build APK + IPA + GitHub Release khi tag `v*` |

## Firmware

- OLED 0.96: SDA=D2, SCL=D1
- Cảm biến đất: A0 (% ẩm)
- Relay: D5, jumper **HIGH** (HIGH=ON, LOW=OFF) — boot không kêu
- Cắm nguồn → **AUTO**
- Portal: AP `SmartFarm` → http://192.168.4.1 (giữ FLASH 5s)
- MQTT Chip ID: `8266`

## App

```bash
cd mobile
flutter pub get
flutter run
```

- AUTO: tưới theo ngưỡng % (chỉnh trên app)
- MANUAL: bật/tắt bơm tay

## Release (GitHub Actions)

Push tag:

```bash
git tag v1.0.0
git push origin v1.0.0
```

Hoặc Actions → *Build & Release* → Run workflow.

Artifacts: `DoAm-*.apk`, `DoAm.aab`, `DoAm-unsigned.ipa`
