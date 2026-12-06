# 隐码 Redact — on-device screenshot privacy redaction (native iOS app)

Native SwiftUI port of the [Redact (隐码)](https://github.com/ScriptingApp/scripts/tree/main/Redact)
Scripting script v0.2.0 (MIT). The original runs inside the Scripting host app; this is a
standalone iOS app that can be installed as an IPA.

## Features

- **Intake**: latest screenshot, Photos picker, clipboard paste; optional auto-load on launch.
- **On-device recognition**: Vision OCR (Simplified / Traditional Chinese / English) + local
  rules (ID checksum, bank-card Luhn, email, URL, IPv4, plate, verification code, password,
  name/address key-value, long-number fallback) + face + barcode detection + system NLP
  (NLTagger personal names, NSDataDetector addresses).
- **Four cover styles**: mosaic / solid / blur / rainbow; solid has 4 presets + a custom
  ColorPicker.
- **Review**: category-grouped toggles, tap a block on the image to toggle it, press-and-hold
  to peek the original, manual drag boxes + undo.
- **Export**: PNG re-encoded from pixels (GPS/EXIF stripped); save to Photos or share.

No network requests. All processing on-device.

## Build

GitHub Actions (`.github/workflows/build-ipa.yml`) builds an unsigned IPA on a macOS runner:

```bash
python3 redact_api.py build-ipa --public   # via the registered custom.github credential
```

Install the unsigned IPA with Sideloadly / AltStore self-signing.

## Version

1.0.0 (build 1). Bundle ID `com.shidongliang.redact`, display name 隐码.
