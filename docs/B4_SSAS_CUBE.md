# B4: SSAS cube

Task B4 of the brief: data source, dimensions, hierarchies, measures, deployed cube.
Analysis Services, Multidimensional mode. Project: `ssas/`. Database: `ONDA_SSAS`. Cube: `ONDA_CUBE`. Data source: `ONDA DW`. Data source view: `ONDA-DSV`.

## 1. Data source view

Source: `ONDA_DW`. Named queries live in the SSAS project, so no table is changed.
The SSAS service account needs `db_datareader` on `ONDA_DW`.
`fact_passagers_zone` is split in two named queries (scope RESEAU and AEROPORT) so the two levels are never added together.

## 2. Dimensions

| Dimension | Hierarchy | Other attributes |
|---|---|---|
| Temps | Calendrier: Annee > Trimestre > Mois | Mois De L Annee, Saison, Phase Covid |
| Aeroport | Geographie: Region > Ville > Aeroport | Type Aeroport |
| Zone Origine | Hierarchie: Group Zone > Zone (level name as built) | Zone, Groupe Zone |
| Type Trafic | | Type |
| Statut Donnee | | Statut (0 = observed, 1 = estimated) |

## 3. Measure groups

| Measure group | Measures (without row counts) | Dimensions |
|---|---|---|
| Trafic Mensuel | Passagers, Passagers Internationaux, Passagers Nationaux, Mouvements, Fret Tonnes, Passagers Avec Ventilation | Temps, Aeroport, Statut Donnee |
| Trafic Par Type | Passagers Par Type | Temps, Aeroport, Type Trafic |
| Zone Reseau | Passagers Zone Reseau | Temps, Zone Origine |
| Zone Aeroport | Passagers Zone Aeroport | Temps, Aeroport, Zone Origine |

## 4. Settings

- `NullProcessing = Preserve` on the sum measures: an empty cell stays empty and is not turned into 0.
- `IgnoreUnrelatedDimensions = False`: a total is not repeated under a dimension that does not apply.
- Filtering on Statut Donnee empties the type and zone measures, because they are not linked to it.
- No default member on Statut Donnee: without a filter, totals include the estimated rows.

## 5. Checks

MDX queries run in SSMS on the deployed cube, 2026-11-30.

| Check | Expected | Obtained | Status |
|---|---|---|---|
| Row counts (monthly / type / zone network / zone airport) | 1804 / 2389 / 450 / 355 | 1804 / 2389 / 450 / 355 | OK |
| Passagers, all rows (rounded) | 191,634,812 | 191,634,812 | OK |
| Mouvements, all rows (rounded) | 1,529,547 | 1,529,547 | OK |
| Fret Tonnes, all rows | 590,714.158 | 590,714.158 | OK |
| Passagers Par Type | 171,506,713 | 171,506,713 | OK |
| Passagers Zone Reseau | 152,946,768 | 152,946,768 | OK |
| Passagers Zone Aeroport | 21,790,274 | not captured | TO CHECK |
| Observed passengers 2019 / 2021 | 25,075,677 / 4,002,984 | 25,075,677 / 4,002,984 | OK |
| Observed passengers 2022 / 2023 / 2024 / 2025 | 20,599,033 / 26,956,340 / 32,652,602 / 36,353,756 | same | OK |
| Observed passengers 2026 | 32,909,043 | 32,909,043 | OK |
| Empty cargo (ERH and BSM, 202501) | (null) | (null) | OK |
| Real zero cargo (BSM, 202505) | 0 | 0.000 | OK |
| Growth 2023 / 2024 / 2025 (observed) | 30.86% / 21.13% / 11.33% | same | OK |
| International share 2019 / 2022 / 2023 | 88.23% / 89.91% / 90.38% | same | OK |
| International share 2024 / 2025 / 2026 | 89.49% / 89.23% / 89.29% | same | OK |
| Zone network 2025, 7 zones (largest: Europe) | Europe 26,786,371 | 7 zones match, Europe 26,786,371 | OK |

The Annee attribute also lists an `Unknown` member (added by SSAS). It is empty in this check.

## 6. Run it on another machine

- Open `ssas/ONDA_SSAS/ONDA_SSAS.slnx`.
- The data source holds the author's SQL Server name. Set your own, and do not commit that change.
- Set your own Analysis Services server in Project Properties > Deployment, then Deploy.
- Give the SSAS service account `db_datareader` on `ONDA_DW`.
- Deployment tested on an Analysis Services instance, Enterprise Developer edition. On the author's Standard Developer instance, deployment failed with "edition ... is not supported by the client".
