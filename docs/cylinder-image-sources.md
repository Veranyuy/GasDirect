# Cylinder photo sources

Provenance for the brand photos bundled in `assets/images/cylinders/`.
`lib/config/brand_images.dart` maps a product's `brand` to one of those files; any brand
without a file falls back to the drawn cylinder in `lib/widgets/cylinder_art.dart`.

The catalogue carries three brands for now: Tradex, TotalEnergies (Total) and Bocom.
SCTM, Oryx, Afriquia and Glocal were dropped from the catalogue, so their files and
mappings were removed; adding a brand later means a new photo here plus its
`gas_products` row.

**Licensing status for every file below: __not cleared__. These are proprietary brand
images, supplied for development and preview use. Written permission from the rights
holder is required before a public launch.**

## tradex.png

| | |
|---|---|
| Brand owner | Tradex S.A. (Cameroon) |
| Source | Owner-supplied product photo (TradexGaz 12.5 kg cylinder), received in chat |
| URL | None recorded — the file came from the project owner, not from a scrape |
| Received | 2026-11-27 |
| Rights holder | Tradex S.A. |
| Licensing status | Not cleared. Branded product photo with no licence on file. Needs written permission from Tradex. |
| Notes | Replaced the earlier image taken from tradexsa.co, so there is no longer a live source URL to re-download. |

## total.png

| | |
|---|---|
| Brand owner | TotalEnergies |
| Source | Owner-supplied product photo (Totalgaz cylinder), received in chat |
| URL | None recorded — the file came from the project owner |
| Received | 2026-11-27 |
| Rights holder | TotalEnergies SE |
| Licensing status | Not cleared. Corporate product imagery; commercial reuse in a third-party ordering app is not granted by default. Request permission through TotalEnergies brand/partner channels. |
| Notes | Replaced the earlier 94×177 TotalEnergies media-library derivative, which was visibly soft when upscaled. |

## bocom.png

| | |
|---|---|
| Brand owner | Bocom (Bocom Gaz, Cameroon) |
| Source | Owner-supplied product photo (12.5 kg cylinder), received in chat |
| URL | None recorded — the file came from the project owner |
| Received | 2026-11-27 |
| Rights holder | Bocom |
| Licensing status | Not cleared. Needs written permission from Bocom before a public launch. |
| Notes | New brand in the catalogue. Refill price is 6,500 FCFA, the price Cameroon fixes for a 12.5 kg refill; retail depots list Bocom at 6,500. Buea traded well above it during the Aug–Nov 2026 shortage, so re-check at launch. |

## Before public launch

- [ ] Written permission (or a brand asset-pack licence) for Tradex, TotalEnergies and Bocom.
- [ ] Re-confirm Bocom's refill price at launch. 6,500 FCFA is the homologated 12.5 kg refill price (and Buea vendors reported paying 6,500–6,800 before the 2026 shortage), but the Admin Panel is the place to change it if the local depot quotes more.
- [ ] Replace any photo with an officially supplied asset once permission is granted.
- [ ] Keep this file updated if an image is swapped, and delete photos whose permission is refused.

## Processing applied (all three)

Trimmed to the cylinder on its white background, padded 3% so the edge never touches
the card border, scaled to 320 px tall, quantised to a 256-colour palette, saved as PNG
(24–28 KB each). The originals in `.cloud-attachments/` are chat attachments, not part
of the repository.
