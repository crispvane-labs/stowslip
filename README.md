# StowSlip

Non-custodial, 100% offline emergency QR code and 1D retail barcode slip
utility built with Flutter (Android, iOS, macOS, Windows).

- Dual QR (ECC-H) + 1D retail barcode slip with price, currency and expiry.
- AES-256-GCM encrypted local vault, optional biometric and 4-digit PIN lock.
- Zero-EXIF PNG export and vector A4 / US Letter PDF printing.
- No network access: release builds declare no network permission.

## Develop

```
flutter pub get
flutter analyze
flutter test
```

## Build a release APK

```
flutter build apk --release
```

Before distributing, follow the release checklist in `SECURITY.md` (private
signing key, neutral build path, manifest permission check).

See `PRIVACY.md`, `SECURITY.md`, `TRADEMARK_NOTICE.md` and
`docs/IMPLEMENTATION_PLAN.md` for policies and design notes.
