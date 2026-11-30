# GreenFlow Alberta

Can Alberta's oil and gas operators produce more while flaring and venting less?
Capstone project, SAIT Business Intelligence & Data Analytics.

**Stack:** Azure Data Factory · ADLS Gen2 · Azure SQL Database · Power BI
**Architecture:** Medallion (Bronze → Silver → Gold), fully automated from the AER website
**Data:** Alberta Energy Regulator (AER) ST60, 2020-01 to 2026-09, 689,005 battery-month rows

## Power BI dashboard (methane review)

![Early Warning](images/images/dashboard_early_warning.png)
![Historical](images/images/dashboard_historical.png)
![Data Quality](images/images/dashboard_data_quality.png)

## Azure resources and data model

![Resource group rg-greenflow](images/images/azure_resource_group.png)
![Power BI model](images/images/powerbi_model.png)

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

![PL_Backfill_Archive](images/images/adf_pl_backfill_archive.png)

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

![PL_Load_Monthly](images/images/adf_pl_load_monthly.png)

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

![PL_Load_Staging](images/images/adf_pl_load_staging.png)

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

### 4. `PL_Master_GreenFlow` (planned)

```
Execute PL_Load_Monthly ──► Execute PL_Load_Staging
```
+ monthly schedule trigger (after AER publishes, end of month). `PL_Backfill_Archive` is
run manually only when history must be reloaded.

## Run results

| Pipeline | Result |
|----------|--------|
| PL_Backfill_Archive | 6 ZIPs → `raw/st60/archive/2020…2025`, 12 CSV + 12 XLSX each |
| PL_Load_Monthly | 9 CSVs → `raw/st60/archive/2026` (Jan–Sep 2026) |
| PL_Load_Staging | 81 CSVs → `stg.st60_raw`, 689,086 rows |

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
