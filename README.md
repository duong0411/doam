# doam

App + firmware **độ ẩm đất ESP8266** + **ESP32-CAM MQTT stream** + nhận diện lá **xanh / vàng** (ncnn on-device).

Repo: [github.com/duong0411/doam](https://github.com/duong0411/doam)

## Cấu trúc

| Thư mục | Mô tả |
|---------|--------|
| `SmartFarm_ESP8266/` | Firmware ESP8266 (OLED, đất A0, relay D5, WiFi portal, MQTT) |
| `firmware/ESP32_CAM_MqttStream/` | Firmware ESP32-CAM stream JPEG AES → MQTT |
| `mobile/` | App Flutter (Chip ID `8266`) — đất/bơm + camera + AI lá |
| `tools/export_leaf_ncnn.py` | Tải weights PlantVillage → export ncnn |
| `.github/workflows/release.yml` | Build APK + IPA + GitHub Release khi tag `v*` |

## MQTT (nguồn sự thật: firmware)

Broker: `wss://mqtt.duynguyen.io.vn:443/mqtt`

**Chip ID mặc định:** `8266`

### Đất / bơm (ESP8266)

| Topic | Payload |
|-------|---------|
| `tele/8266/status` | `online` / `offline` |
| `tele/8266_soil_greenhouse/status` | `{"value":%}` |
| `tele/8266_pump/status` | `{"value":"ON\|OFF"}` |
| `tele/8266_mode/status` | `{"value":"AUTO\|MANUAL"}` |
| `tele/8266_rules/status` | thresholds JSON |
| `cmnd/8266_pump/POWER` | `ON` / `OFF` (MANUAL) |
| `cmnd/8266_mode/POWER` | `AUTO` / `MANUAL` |
| `cmnd/8266_rules/SET` | JSON ngưỡng |

### Camera (ESP32-CAM MQTT stream)

| Topic | Payload |
|-------|---------|
| `tele/8266_cam/status` | `online` / `offline` |
| `tele/8266_cam/frame` | binary `SFC1` + w/h + IV + AES-128-CBC JPEG |
| `cmnd/8266_cam/STREAM` | `ON` / `OFF` |
| `cmnd/8266_cam/SNAP` | chụp 1 frame |

AES mặc định hex: `536d6172744661726d43616d4b657921` (`SmartFarmCamKey!`)

Trên SoftAP `ESP32-CAM-MQTT`, đặt **Chip ID = 8266** (mặc định firmware đã là 8266).

## AI lá (on-device ncnn)

- Model: MobileNetV2 38-class PlantVillage → gộp **green (healthy)** / **yellow (diseased/chlorosis)**
- Weights nguồn: https://huggingface.co/Daksh159/plant-disease-mobilenetv2 (`mobilenetv2_plant.pth`)
- File app: `mobile/assets/models/leaf_health.{param,bin}`
- Native: `mobile/native/leaf_ncnn` (C++ + FFI)

Xuất lại model:

```bash
python tools/export_leaf_ncnn.py
```

## App

```bash
cd mobile
flutter pub get
flutter run
```

Tab **Đất & bơm** · Tab **Camera lá** (stream MQTT + suy luận ncnn).

Không đổi mặc định AUTO tưới trên firmware ESP8266 (giữ nguyên boot AUTO sẵn có).

## Release (GitHub Actions)

```bash
git tag v1.1.0
git push origin v1.1.0
```

Hoặc Actions → *Build & Release* → Run workflow.

Artifacts: `DoAm-*.apk`, `DoAm.aab`, `DoAm-unsigned.ipa`

### iOS signing (tùy chọn)

Workflow hiện đóng gói **IPA unsigned** (`flutter build ios --no-codesign`) — chạy được trên CI không cần cert.

Để có IPA cài được thiết bị, thêm secrets (khi sẵn sàng):

| Secret | Mô tả |
|--------|--------|
| `IOS_CERTIFICATE_BASE64` | .p12 export (base64) |
| `IOS_CERTIFICATE_PASSWORD` | mật khẩu p12 |
| `IOS_PROVISIONING_PROFILE_BASE64` | provisioning profile (base64) |
| `IOS_TEAM_ID` | Apple Team ID |

APK Android luôn build được với debug signing trong workflow hiện tại.
