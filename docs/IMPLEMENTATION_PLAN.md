# StowSlip — Implementation Plan (Model A: Non-Custodial Local-First Mobile App)

**Baseline Date:** 26 December 2026  
**Brand Name:** `StowSlip` (cleared across IP Australia, ASIC, WIPO, USPTO, EUIPO, and global app/extension stores; zero reserved-syllable overlap)  
**Target Workspace (upon approval):** `./ (StowSlip project root)`  
**Platforms:** Flutter Mobile (**iOS 26 SDK+** and **Android 16 / API 36+**, 16 KB ELF aligned)  
**Architecture Model:** **Model A — Non-Custodial Local-First Utility** (zero custody of funds, zero AFSL/APRA/AUSTRAC licensing hurdle, 100% offline emergency operation)

---

## Goal Description

Build **StowSlip**, a zero-PII, offline-first Flutter mobile application for iOS and Android that lets people DIY-create, store, and print emergency-fund slips (for food, bottled water, or medicine) from existing licensed bank payment QR payloads (NPP PayID/PayTo, EMVCo MPM, SEPA EPC, UPI) or supermarket/pharmacy prepaid gift-card QR and 1D barcodes.

Each emergency slip is displayed on a **single scrollable phone screen** and exported/printed with a strict, high-contrast scannable vertical layout:

1. **Top Header (above the QR code):**
   - **Price & Currency Country Code** (e.g., `AU · AUD \$50 and 00 cents` / `AU · AUD \$50.00`)
   - **Expiry Date of the QR Code and Barcode** directly below the price (e.g., `Expires: 31 Dec 2027` or `No expiry`)
2. **Primary Matrix Code:**
   - **QR Code** (ISO/IEC 18004, `ECC-H` 30% damage resilience, pure `#000000` modules on `#FFFFFF` with 4-module quiet zone)
3. **Secondary Retail Barcode (directly below the QR code):**
   - **1D Barcode** (supporting **Code 128**, **EAN-13**, **UPC-A**, **ITF / Interleaved 2 of 5**, and **Code 39** used by banks, supermarkets, and pharmacies) with the **human-readable barcode numbers displayed directly below the barcode** (plus optional masked PIN display)
4. **Bottom Footer Caption:**
   - Updated bottom info text (`<Country> · <Currency> \$X and Y cents`), optional emergency category tag (*Food / Bottled Water / Medicine*), and `"Treat as cash — anyone who scans this slip may redeem it"` notice.

Users can save zero-EXIF high-DPI PNGs to **Photos** (with 1-tap guided handoff to iOS Hidden Album / Android Locked Folder), export PNG or wallet-cut A4/Letter PDF to **Device Documents / Files**, **Print** directly via AirPrint / Android Print Framework, or keep slips inside StowSlip's **biometric-locked encrypted local vault** searchable with full **MIT Libraries Boolean & search operators**.

---

## User Review Required

> [!IMPORTANT]
> **Monetization & GitHub Enterprise Visibility Assumption:** In the final design question, you added the dual QR + 1D Barcode + top price/expiry layout requirement. This plan defaults to the **(Recommended) 100% Free & Open-Source Utility** tier (zero ads, zero IAP/subscriptions, zero tracking; stays **Private** on `https://github.com/crispvane-labs` during build, with optional Touch-ID-gated Public OSS flip post-launch including `TRADEMARK_NOTICE.md`). Please flag if you prefer **Permanently Private Source** or **Freemium One-Time Pro Unlock** before approving.

> [!WARNING]
> **OS Sandbox Limit on Locked Albums:** Neither iOS nor Android exposes a public API allowing third-party apps to write images directly into the system **Hidden Album** (iOS) or **Google Photos Locked Folder** (Android). StowSlip solves this two ways: (1) an in-app **Biometric-Locked Encrypted Local Vault** (Face ID / Touch ID / Android BiometricPrompt), and (2) zero-EXIF export to Photos/album with an immediate guided step to move into Hidden/Locked Folder.

> [!CAUTION]
> **Legal & Compliance Guardrails Built Into This Plan:**
> - **Non-Custodial Boundary:** StowSlip never holds, clears, or transmits money (avoiding ASIC *Corporations Act 2001* s 763D NCP/AFSL, APRA SVF, and AUSTRAC AML/CTF custody triggers).
> - **Trademark Attribution:** Includes `"QR Code is a registered trademark of DENSO WAVE INCORPORATED."` in `Help -> Legal & Licenses` and `THIRD_PARTY_NOTICES.md`.
> - **No Restricted Emblems:** Uses original monochrome iconography only—no Red Cross/Red Crescent emblems (*Geneva Conventions Act 1957 (Cth)*), no bank logos, and no banknote artwork.
> - **Touch ID & Human-Submit Gates:** All external GitHub Enterprise pushes and store submissions require native macOS Touch ID (`[Touch ID required]`), and final Apple App Store Connect `"Submit for Review"` clicks remain strictly human-only.

---

## System Architecture & Data Flow

```mermaid
flowchart TD
    A["DIY Input Modes (Offline)"] --> B["Slip Validator & Formatter"]
    A1["1. Scan/Import Gift Card QR + Barcode"] --> A
    A2["2. Build Fixed-Amount Bank QR (PayID/EMVCo/SEPA/UPI)"] --> A
    A3["3. Paste Custom Payment/Voucher Payload"] --> A

    B --> C["Single Scrollable Slip Renderer"]
    C --> C1["Top: Country + Currency Price + Expiry Date"]
    C --> C2["Middle: ISO/IEC 18004 ECC-H QR Code (#000 on #FFF)"]
    C --> C3["Below QR: 1D Barcode + Barcode Numbers Directly Below Barcode"]
    C --> C4["Bottom: Info Text ($X and Y cents) + Emergency Tag"]

    C --> D["Encrypted Local Vault (Biometric Lock + Boolean Search)"]
    C --> E["Zero-EXIF PNG Export (Photos + Guided Locked Album)"]
    C --> F["Files / Documents Export (PNG & A4/Letter Cut-Out PDF)"]
    C --> G["Native Print (AirPrint / Android Print Framework)"]
```

---

## Global Design & Compliance Standards Enforced

* **Accessible Pure Monochrome UI (WCAG 2.2 AA):**
  * **Light Mode:** `#FFFFFF` backgrounds, `#000000` text; unselected buttons `#000000` bg + `#FFFFFF` text (4 rounded corners); selected/active buttons `#FFFFFF` bg + `#000000` text + `✓ ` prefix + `#000000` outline.
  * **Dark Mode:** `#000000` backgrounds, `#FFFFFF` text; unselected buttons `#FFFFFF` bg + `#000000` text (4 rounded corners); selected/active buttons `#000000` bg + `#FFFFFF` text + `✓ ` prefix + `#FFFFFF` outline.
  * **Scannable Card Surface Exception:** The QR + 1D Barcode card region always renders `#000000` bars/modules on `#FFFFFF` paper surface (even in Dark Mode) so retail POS scanners never invert or fail.
* **Keyboard & Interaction Ergonomics:** Tapping or swiping outside any focused text field immediately dismisses the on-screen keyboard (`FocusManager.instance.primaryFocus?.unfocus()`).
* **Settings & Help Architecture:**
  * `Settings` → `Switch Light/Dark modes` (`Light mode`, `Dark mode`, `Auto mode`), `Biometric Vault Lock`, and `Shortcut Mapping` (all shortcuts unassigned by default; user clicks to assign).
  * `Help` → `Search Help` (pinned at top), followed alphabetically by `About StowSlip`, `Features and Usage guide`, `Legal & Licenses`, `Privacy & Security`, `Report a Concern`, and `Third Party Notices & Consent` (no `Insert Search Operator` or `Search Operator & Command Reference`).
* **Boolean Search Engine (Vault & Help):** Full parser implementing MIT Libraries search operators: `AND`, `OR`, `NOT` / `-`, parentheses `(...)`, exact phrase `"..."`, truncation `*`, wildcards `?`/`#`, `NEAR/n`, and structured field qualifiers (`currency:`, `country:`, `tag:`, `expires:`, `barcode:`).
* **Zero-PII Local Git & Dual-Target Split:** Git configured with `StowSlip Contributors <contributors@users.noreply.github.com>`, strict `.gitignore`, zero personal paths/emails in source or history, and public privacy/support docs mapped to `https://crispvanelabs.com/stowslip`.

---

## Proposed Changes (Strict One-Feature-at-a-Time Build Sequence)

Each feature below is implemented, tested automatically, and handed to you with a **numbered manual verification checklist** and local Git checkpoint before starting the next feature.

---

### Milestone 0 — Zero-PII Flutter Project Scaffold & Theme Foundation

#### [NEW] `pubspec.yaml`, `.gitignore`, `lib/theme/stowslip_theme.dart`, `lib/widgets/monochrome_button.dart`, `lib/widgets/keyboard_dismiss_wrapper.dart`
* Initialize Flutter project inside `./ (StowSlip project root)` with neutral local Git identity.
* Configure Android `compileSdk 36` / `targetSdk 36`, 16 KB ELF alignment, R8 shrinking (`minifyEnabled` + `shrinkResources`), and iOS `26` SDK with signed `ios/Runner/PrivacyInfo.xcprivacy`.
* Implement pure monochrome Light/Dark/`Auto mode` theme tokens, four-rounded-corner inverted `MonochromeButton` with dynamic `✓ ` active/selected prefix & outline, and global tap/swipe-outside keyboard dismissal wrapper.

---

### Feature 1 — Single-Screen Scrollable Dual QR + 1D Barcode Slip Generator (Top Price/Expiry + Bottom Caption)

#### [NEW] `lib/models/emergency_slip.dart`, `lib/services/payload_builder.dart`, `lib/widgets/emergency_slip_card.dart`, `lib/screens/slip_editor_screen.dart`
* **Input Model:** Supports (1) scanning/importing existing gift-card QR + 1D barcode, (2) building open-standard fixed-amount bank transfer QRs (NPP PayID / EMVCo MPM / SEPA EPC / UPI), or (3) pasting custom payloads.
* **Dual-Code Validation:** Validates QR payload (ISO/IEC 18004, `ECC-H`) and optional/paired 1D barcode symbology (`Code 128`, `EAN-13`, `UPC-A`, `ITF`, `Code 39`) with checksum verification where required by symbology.
* **Exact Scrollable Layout:**
  1. **Top (above QR):** Country + ISO-4217 currency & exact amount (`AU · AUD \$50 and 00 cents`), with **Expiry Date of QR code and barcode** directly underneath (`Expires: DD MMM YYYY` or `No expiry`).
  2. **Center:** High-contrast `ECC-H` QR code (`#000000` on `#FFFFFF`, 4-module quiet zone).
  3. **Below QR:** High-contrast 1D retail barcode (`#000000` on `#FFFFFF`) with the **human-readable barcode numbers displayed directly below the barcode**.
  4. **Bottom:** Dynamic info text (`AU · AUD \$50 and 00 cents`), optional emergency tag (*Food / Bottled Water / Medicine*), and `"Treat as cash"` disclaimer.
* **Tests:** Unit tests for amount-to-caption formatting (`\$X and Y cents`), expiry formatting, barcode symbology validation, and widget tests verifying vertical visual order and monochrome contrast.

---

### Feature 2 — Zero-EXIF Save to Photos & Guided Locked-Album Handoff

#### [NEW] `lib/services/slip_image_exporter.dart`, `lib/services/photos_saver_service.dart`, `lib/widgets/locked_album_guide_sheet.dart`
* Render `EmergencySlipCard` off-screen at 300 DPI pure RGB PNG, stripping all EXIF/tEXt/iTXt/zTXt metadata chunks.
* Save cleanly to iOS Photos / Android MediaStore (`StowSlip` album) with least-privilege add-only Photos permission (`NSPhotoLibraryAddUsageDescription`).
* Display an immediate, accessible 1-tap guided sheet explaining how to move the saved slip into iOS **Hidden Album** or Android **Google Photos Locked Folder**.

---

### Feature 3 — Export to Device Documents & Printable A4/Letter Emergency PDF

#### [NEW] `lib/services/pdf_print_service.dart`, `lib/services/documents_export_service.dart`
* Export zero-EXIF PNG or vector-crisp **A4 / US Letter PDF** (preserving exact top price/expiry → QR → 1D barcode → bottom caption layout with dashed wallet cut lines) to Device Documents / Files (`path_provider` + native file picker/share sheet).
* Trigger native **AirPrint (iOS)** and **Android Print Framework** directly from the slip screen.

---

### Feature 4 — Biometric-Locked Local Vault, Full Boolean Search, Settings & Help

#### [NEW] `lib/services/vault_storage_service.dart`, `lib/services/boolean_search_parser.dart`, `lib/screens/vault_screen.dart`, `lib/screens/settings_screen.dart`, `lib/screens/help_screen.dart`
* Encrypted on-device storage (`flutter_secure_storage` + AES-GCM encrypted local vault file) gated by Face ID / Touch ID / Android BiometricPrompt with lock-on-background timeout.
* Full MIT Libraries **Boolean & Search Operator** engine (`AND`, `OR`, `NOT`/`-`, `(...)`, `"..."`, `*`, `?`/`#`, `NEAR/n`, and field filters `currency:`, `tag:`, `expires:`, `barcode:`) for both the Slip Vault and `Help -> Search Help`.
* Complete `Settings` (`Switch Light/Dark modes` with `Auto mode`, `Biometric Vault Lock`, `Shortcut Mapping` unassigned by default) and alphabetical `Help` hub (including DENSO WAVE `"QR Code"` notice and zero-PII `PRIVACY.md` / `SECURITY.md` / `TRADEMARK_NOTICE.md`).

---

### Feature 5 — Camera Live Scan, Photo/Documents/Google Drive Import & Auto Barcode-to-Dual-Code Conversion (`DONE` — `checkpoint-f5`)
* `lib/services/code_scanner_service.dart`, `lib/services/media_import_service.dart`, `lib/screens/camera_scanner_screen.dart`.

---

### Feature 6 — Optional 4-Digit PBKDF2 PIN Code Lock (`DONE` — `checkpoint-f6`)
* `lib/services/pin_lock_service.dart`: salted PBKDF2-HMAC-SHA256 (`100,000` iterations, constant-time compare, persistent escalating lockout after 5 failed attempts), Settings PIN setup/change/remove, and Vault unlock alongside or instead of biometrics.

---

### Feature 7 — macOS & Windows Laptop Webcam Support (`DONE` — `checkpoint-f7`)
* `lib/services/desktop_webcam_service.dart`, `macos/`, `windows/`, App Sandbox camera/file/print entitlements, live webcam alignment guide, and desktop **`Take Card Photo`** webcam shutter capture.

---

### Feature 8 — 100% Air-Gapped Offline Mode & Full-Screen Scan View (`DONE` — `checkpoint-f8`)
* `lib/services/offline_cache_service.dart`, `lib/screens/fullscreen_slip_screen.dart`, zero-network automated enforcement across `lib/`, Android Release manifest, and macOS Release entitlements.

---

### Feature 9 — Default `Documents/StowSlip_app_data` & `Choose Folder` Cloud-Drive Sync (`DONE` — `checkpoint-f9`)
* `lib/services/data_directory_service.dart`: AES-256-GCM encrypted `StowSlip_app_data` default storage + native OS `Choose Folder` picker for alternate local folders or mounted Google Drive, iCloud Drive, Dropbox, and OneDrive folders.

---

### Phase 3 — 4-Way Cross-AI Adversarial Audit Triage & Hardening (`DONE` — `checkpoint-phase3-4way-triaged`)
* Triaged independent audits from **Claude Code**, **GitHub Copilot**, and **Grok Build**: stripped merged Android `INTERNET`/`ACCESS_NETWORK_STATE` and ML Kit `datatransport` components in Release, disabled Android backup/cleartext, encrypted `StowSlip_app_data` & offline cache with AES-256-GCM, added persistent PIN attempt lockout, blocked Settings lock-weakening while locked, fixed macOS Keychain `-34018` fallback, replaced Boolean wildcard regex with linear-time matcher, fixed PDF `€`/`₹` and SEPA/UPI currency guards, added WCAG 2.2 AA focus rings & live regions, and added external `key.properties` Release signing support (`84/84` automated tests passing).

---

### Phase 4–5 — Beta & Store Release Pipeline (Post-Audit)

* **Phase 3:** OWASP MASVS v2.1 audit, CycloneDX SBOM, `audit_project.py --target github --strict` + `--target android` + `--target ios`, and source-only 3-way Cross-AI audit packets (Claude Code, Grok Build, GitHub Copilot).
* **Phase 4 (`[Touch ID required]`):** Private GitHub Enterprise (`crispvane-labs/stowslip`) RC backup, Apple TestFlight (`\$0` wave → `~\$100–\$200` 5 NDA testers), Google Play Closed Testing (`16–20` testers × `14` days).
* **Phase 5 (`[Touch ID required]` + Human-Only Apple Submit):** Phased rollout (`10% -> 100%`) and optional Public OSS flip with `TRADEMARK_NOTICE.md`.

---

## Verification Plan

### Automated Tests
After each feature milestone, run:
```bash
flutter analyze
flutter test --coverage
python3 "$HOME/.gemini/config/skills/app-extension-lifecycle/scripts/audit_project.py" \
  --path ./ (StowSlip project root) --target github --strict
```

### Manual Verification
At the end of **every single feature** (Features 1 through 4), execution pauses and delivers a **numbered manual verification checklist** covering:
1. Exact setup & happy-path verification (including scanning the generated QR + 1D barcode with a second phone/scanner camera and verifying top price/expiry → QR → 1D barcode → barcode numbers directly below the barcode → bottom caption layout).
2. Edge & failure cases (empty/invalid payloads, `$0.00` or max amounts, expired dates, Airplane Mode / offline operation, denied Photos/Camera permissions, screen rotation, Light/Dark/`Auto mode`, and tap/swipe-outside keyboard dismissal).
3. Regression smoke check on the previous connected feature.
