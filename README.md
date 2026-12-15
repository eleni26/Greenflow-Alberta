# GreenFlow Alberta

Can Alberta's oil and gas operators produce more while flaring and venting less?
Capstone project, SAIT Business Intelligence & Data Analytics.

- **Stack:** Azure Data Factory · ADLS Gen2 · Azure SQL Database · Power BI
- **Architecture:** Medallion (Bronze → Silver → Gold), fully automated from the AER website
- **Data:** Alberta Energy Regulator (AER) ST60, 2020-01 to 2026-09, 689,005 battery-month rows

**Proposed client:** Alberta Energy Regulator (AER) environmental analysts.
**Question they need answered:** which operators should we review first for methane from venting and flaring?

## Key findings

- **88 operators** fall in the Priority (8) or Review (80) tiers for Apr–Sep 2026, out of 315 eligible operators.
- Province-wide methane intensity (MAGDI) dropped from **174 to 98** m³ MAV per 1,000 BOE between 2020 and 2025.
- Venting fell from **24% to 10%** of gas disposal (2020 → 2025), but venting still drives **89%** of methane-weighted volume, because vented gas is almost pure methane.
- Methane-weighted volume (MAV) fell **34.0%**, from 140.9M to 93.0M m³, between 2020 and 2025.
- **Wainwright** is the largest field centre by MAV: 146.8M of 704.4M m³ (about 21%) over 2020–2025.
- **60 operators** are a persistent concern (high both recently and historically), and **27** are new concerns.
- The tiers hold up when the flare assumption changes: at 91% flare efficiency instead of 98%, Priority + Review goes from 88 to **84** operators.

## How the score works

**Methane-weighted volume (MAV)** converts vented and flared gas into an estimate of the methane that reaches the air:

```
MAV = 0.90 × vented gas + 0.018 × flared gas
```

- Vented gas is released unburned and is about **90% methane** → weight 0.90
- Flares burn about 98% of methane, so about **2%** slips through: 0.90 × 0.02 → weight 0.018 (adjustable with the *Flare efficiency* filter)

**Methane intensity (MAGDI)** = MAV ÷ production in BOE × 1,000 (BOE = oil m³ × 6.29 + gas 10³m³ × 5.89)

**Review tiers.** Each eligible operator gets one point per flag over the latest six months:

| Flag | Rule |
|------|------|
| 1. High intensity | Six-month MAGDI above the median of eligible operators |
| 2. Rising trend | Last 3 months more than 10% above the previous 3 (threshold adjustable: 5/10/15/20%) |
| 3. High volume | Top 25% of eligible operators by MAV |

Score 0 = Low signal · 1 = Watch · 2 = Review · 3 = Priority

**Eligibility.** Production > 0 and all 6 months reported. Missing months are never treated as zero; excluded operators get a status, not a tier.

**Limits.** MAGDI is an index of reported venting and flaring, not measured emissions; leaks, pneumatics, tanks and compressors are not covered. The 90% methane content and 98% flare efficiency are assumptions (91% is tested on the Data Quality page). Thresholds are analytical choices, not AER rules, and tiers are review priorities, not compliance findings. Battery locations are approximate (±2 km).

## Power BI dashboard (methane review)

**[Open the live interactive dashboard](https://app.powerbi.com/view?r=eyJrIjoiN2U0N2FjMDctZDYyMC00ZTMwLTg3YjEtNmY5NzM0OTAxMzBmIiwidCI6ImY1MmYyMTgzLTlmNjctNGFkMi1iNjU2LTZmNzU0ZmUxOTZjYiIsImMiOjZ9)**

**Early Warning:** which operators to review first, by methane intensity and trend, with a map of battery locations.

![Early Warning](dashboard_early_warning.png)

**Historical:** MAV and MAGDI for 2020–2025, a breakdown by field centre → operator → battery, and recent vs historical concern.

![Historical](dashboard_historical.png)

**Data Quality:** reporting coverage, excluded operators, trend-threshold and flare-efficiency sensitivity, and methodology.

![Data Quality](dashboard_data_quality.png)

## Azure resources and data model

![Resource group rg-greenflow](azure_resource_group.png)
![Power BI model](powerbi_model.png)

---

# Azure Data Factory

Factory: **adf-greenflow** (resource group `rg-greenflow`, Canada Central)
Source: **AER ST60**, crude oil and bitumen batteries' monthly flaring, venting and production data

> This section documents the pipeline design and every dynamic expression.

## Architecture

```
AER website                         ADF                              Azure
──────────                          ───                              ─────
ST60-2020…2023.zip  (www.aer.ca)  ─┐
ST60_2024.zip       (www.aer.ca)  ─┼─ PL_Backfill_Archive ─►  ADLS raw/st60/zip/
ST60_2025.zip       (www.aer.ca)  ─┘   Download → Unzip     ─►  ADLS raw/st60/archive/<year>/
ST60_2026-MM.csv    (static.aer.ca) ── PL_Load_Monthly     ─►  ADLS raw/st60/archive/2026/
                                       PL_Load_Staging     ─►  Azure SQL stg.st60_raw
                                       (stored procedures) ─►  silver → gold
```

## Linked services

| Name | Type | Points to |
|------|------|-----------|
| `LS_AER_Archive` | HTTP, anonymous | `https://www.aer.ca/` (yearly ZIP archive) |
| `LS_AER_Monthly` | HTTP, anonymous | `https://static.aer.ca/prd/documents/sts/st60/` (monthly CSVs) |
| `LS_ADLS` | Azure Data Lake Storage Gen2, account key | storage account `stgreenflow` |
| `LS_AzureSQL` | Azure SQL Database, SQL auth | `sql-greenflow` / `GreenFlowDB` |

## Datasets

| Name | Linked service | Format | Parameter | Path / URL |
|------|----------------|--------|-----------|------------|
| `DS_AER_Archive_Zip` | LS_AER_Archive | Binary, no compression | `year` | see expression below |
| `DS_ADLS_Zip_Save` | LS_ADLS | Binary, no compression | `year` | `raw / st60/zip / @concat('ST60-', dataset().year, '.zip')` |
| `DS_ADLS_Zip_Read` | LS_ADLS | Binary, **ZipDeflate** | `year` | same path as Zip_Save |
| `DS_ADLS_Raw` | LS_ADLS | Binary, no compression | `folder` | `raw / @dataset().folder /` |
| `DS_AER_Monthly_CSV` | LS_AER_Monthly | Binary, no compression | `month` | `@concat('ST60_', dataset().month, '.csv')` |
| `DS_ADLS_Monthly` | LS_ADLS | Binary, no compression | `month` | `raw / @concat('st60/archive/', substring(dataset().month, 0, 4)) / @concat('ST60_', dataset().month, '.csv')` |
| `DS_ADLS_ST60_CSV` | LS_ADLS | DelimitedText, comma, `"`, **no header** | none | `raw / st60/archive /` |
| `DS_SQL_Staging` | LS_AzureSQL | Azure SQL table | none | `stg.st60_raw` |

**`DS_AER_Archive_Zip` relative URL.** AER used three different naming patterns:

| Years | URL |
|-------|-----|
| 2020–2023 | `prd/documents/sts/st60/ST60-<year>.zip` |
| 2024 | `documents/sts/st60/ST60_2024.zip` |
| 2025+ | `prd/documents/sts/st60/ST60_<year>.zip` |

```
@if(equals(dataset().year, '2024'),
    'documents/sts/st60/ST60_2024.zip',
    if(greaterOrEquals(int(dataset().year), 2025),
       concat('prd/documents/sts/st60/ST60_', dataset().year, '.zip'),
       concat('prd/documents/sts/st60/ST60-', dataset().year, '.zip')))
```

## Pipelines

### 1. `PL_Backfill_Archive` (one-time history load, 2020–2025)

![PL_Backfill_Archive](adf_pl_backfill_archive.png)

```
ForEach (Sequential)
  Items: @createArray('2020','2021','2022','2023','2024','2025')
  └─ Download_ZIP ──✓──► Unzip
```

| Activity | Source | Sink |
|----------|--------|------|
| `Download_ZIP` | `DS_AER_Archive_Zip`, year = `@item()` | `DS_ADLS_Zip_Save`, year = `@item()` |
| `Unzip` | `DS_ADLS_Zip_Read`, year = `@item()`, *Preserve zip file name as folder* = off | `DS_ADLS_Raw`, folder = see below |

Unzip sink folder. The 2020–2023 ZIPs contain a `<year>/` folder; 2024+ ZIPs don't:
```
@if(greaterOrEquals(int(item()), 2024), concat('st60/archive/', item()), 'st60/archive')
```

Why two copies: ADF cannot unzip while reading from an HTTP source (`UserErrorSourceNotSeekable`),
so the ZIP is saved to ADLS first, then unzipped from there. The original ZIPs stay in `raw/st60/zip/`.

### 2. `PL_Load_Monthly` (current year, monthly CSVs)

![PL_Load_Monthly](adf_pl_load_monthly.png)

Parameter: `startMonth` (String, default `2026-01-01`)

```
ForEach (Sequential)
  Items: months from startMonth up to the month before last
  └─ Download_CSV
```

ForEach items (AER publishes each month in the last week of the following month, so the loop
stops at the month before last):
```
@range(0, sub(add(mul(sub(int(formatDateTime(utcNow(),'yyyy')),
                          int(formatDateTime(pipeline().parameters.startMonth,'yyyy'))), 12),
                  sub(int(formatDateTime(utcNow(),'MM')),
                      int(formatDateTime(pipeline().parameters.startMonth,'MM')))), 1))
```

`Download_CSV`: source `DS_AER_Monthly_CSV`, sink `DS_ADLS_Monthly`, both with
```
month = @formatDateTime(addToTime(pipeline().parameters.startMonth, item(), 'Month'), 'yyyy-MM')
```

### 3. `PL_Load_Staging` (all raw CSVs → SQL → Silver → Gold)

![PL_Load_Staging](adf_pl_load_staging.png)

```
Copy_To_Staging ──✓──► SP_Load_Silver (silver.usp_load_st60) ──✓──► SP_Build_Gold (gold.usp_build_star)
```

`Copy_To_Staging`:

| Setting | Value |
|---------|-------|
| Source | `DS_ADLS_ST60_CSV` |
| File path type | Wildcard: folder `st60/archive/*`, file `*.csv`, recursive |
| Skip line count | `2` (Run Date line + header; the units row is removed in Silver) |
| Additional column | `source_file` = `$$FILEPATH` |
| Sink | `DS_SQL_Staging`, Insert, use existing table, bulk insert table lock = Yes |
| Pre-copy script | `TRUNCATE TABLE stg.st60_raw` (full reload, so reruns never duplicate) |
| Mapping | default (CSV columns `Prop_0`…`Prop_28` match the staging table by name) |

### 4. `PL_Master_GreenFlow` (live, monthly trigger)

```
Execute PL_Load_Monthly ──► Execute PL_Load_Staging
```
Runs automatically on a monthly schedule trigger (end of month, after AER publishes).
`PL_Backfill_Archive` is run manually only when history must be reloaded.

## Run results

| Pipeline | Result |
|----------|--------|
| PL_Backfill_Archive | 6 ZIPs → `raw/st60/archive/2020…2025`, 12 CSV + 12 XLSX each |
| PL_Load_Monthly | 9 CSVs → `raw/st60/archive/2026` (Jan–Sep 2026) |
| PL_Load_Staging | 81 CSVs → `stg.st60_raw`, 689,086 rows (Silver removes 81 units rows, one per CSV → **689,005** rows) |

## Issues found and fixed

| Error | Cause | Fix |
|-------|-------|-----|
| `UserErrorSourceNotSeekable` | Cannot unzip directly from HTTP | Split into Download_ZIP + Unzip |
| 404 on 2024 ZIP | AER changed URL pattern (no `prd/`, underscore) | Base URL `https://www.aer.ca/` + conditional relative URL |
| 404 on 2025 ZIP | Third pattern (`prd/` + underscore) | Extended the `@if` expression |
| 2024/2025 missing in staging | ZIPs had no year folder; files landed loose | Conditional Unzip sink folder |
| `ForEach should have at least one activity` | Published an empty loop | Add the Copy inside the ForEach first |
| `Expression of type String does not match 'items'` | Missing `@` in front of `createArray` | Expressions must start with `@` |
| Unpublished work lost | Browser refresh discards drafts | Publish after every change |

---

# SQL scripts

| Layer | Build script | Check scripts |
|-------|--------------|---------------|
| Bronze (staging) | `01_create_staging.sql` | `chk_01` – `chk_09`: rows per month/year, units rows, operator name changes, battery transfers, duplicate codes, location benchmark |
| Silver | `02_create_silver.sql` | `chk_10`, `chk_11`: Silver row counts, operator code fix |
| Gold (star schema) | `03_build_star.sql` | `chk_12` – `chk_14`: fact grain, Gold vs source reconciliation, operator SCD Type 2 |

Reference checks pass: totals reconcile to AER ST60, no duplicate battery-months, no orphan keys, no negative volumes.

---

# Team

| Name | Role |
|------|------|
| Eleni Liyew ([@eleni26](https://github.com/eleni26)) | Data architecture & modeling: ADF pipelines, Azure SQL medallion layers, star schema |
| Bhavjeet ([@bhavjeetbrar2-eng](https://github.com/bhavjeetbrar2-eng)) | Data architecture & modeling |
| Khalid Ndari | Methodology & data sources; links the back end to the dashboard |
| Mohamed Taarabet | Dashboard design (Figma) & Power BI visuals |
| Nathan ([@nathansamuda](https://github.com/nathansamuda)) | Power BI visuals |

SAIT Business Intelligence & Data Analytics, 2026. Data: AER ST60 (public). Academic project, not affiliated with the AER.
