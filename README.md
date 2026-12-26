# TableSnap (iOS) — Photo to Excel (.xlsx / .csv) & Text Scanner

Matrix Product #1 (`com.labelforgehq.tablesnap`), built for overseas App Store markets (US, UK, CA, AU, DE, JP, FR, ES).

## Features
- **Document Camera & Import**: Native Apple VisionKit auto-crop scanner, Photo Library import, and PDF page import.
- **Hybrid Extraction Engine**:
  - **On-Device Apple Vision** (100% offline, $0 cost, custom bounding-box row/column table parser).
  - **Optional Cloud AI Precision** via `cloudflare-worker/` + Gemini 2.5 Flash, with automatic offline fallback.
- **Interactive Spreadsheet & Text Editor**: Edit cells, add/delete rows & columns, toggle header rows, live numeric column sums, and clean text line breaks.
- **Zero-Dependency Native Exporters**: Real `.xlsx` (OpenXML + pure-Swift ZIP), UTF-8 BOM `.csv`, TSV clipboard copy (paste directly into Excel / Google Sheets), `.md`, `.txt`, and `.pdf`.
- **StoreKit 2 Monetization**: 3 free scans, then Weekly ($2.99), Annual ($19.99 with 3-day trial), or Lifetime ($29.99).
- **5-Language Localization**: English, German, Japanese, French, Spanish.

## Quick Launch Checklist (Windows -> GitHub Actions -> App Store)
1. Push this folder to a new GitHub repository (e.g., `tablesnap`).
2. Add GitHub Repository Secrets (same as your previous iOS app):
   - `ASC_KEY_ID`
   - `ASC_ISSUER_ID`
   - `ASC_KEY_P8`
3. Run workflow **`Test & Export App Store Screenshots`** in GitHub Actions to verify compilation, unit tests, and download the 5 auto-captured App Store screenshots.
4. In App Store Connect:
   - Create App with Bundle ID `com.labelforgehq.tablesnap` (or let `upload-appstore.yml` auto-register the Bundle ID first).
   - Uncheck **China mainland** under Pricing and Availability.
   - Create IAP products matching `TableSnap.storekit`:
     - `com.labelforgehq.tablesnap.pro.weekly` ($2.99/week)
     - `com.labelforgehq.tablesnap.pro.annual` ($19.99/year, 3-day free trial)
     - `com.labelforgehq.tablesnap.pro.lifetime` ($29.99 non-consumable)
   - Paste ASO copy from `APP_STORE_METADATA.md`.
5. Run workflow **`Archive & Upload to App Store Connect`** to ship build 1.0.0 directly to App Store Connect!
6. (Optional) Deploy `cloudflare-worker/` with `npx wrangler deploy` + `GEMINI_API_KEY` secret to activate Cloud AI Precision.
