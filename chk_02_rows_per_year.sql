/* =====================================================================
   GreenFlow Alberta | chk_02_rows_per_year.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Files and rows per year folder.
   Expected : 7 rows: 2020-2025 with 12 files each, 2026 with 9 (Jan-Sep).
   Finding  : First run showed 2024 and 2025 missing. Their ZIPs had no
              year folder inside, so files landed loose in archive/.
              Fixed in PL_Backfill_Archive (Unzip sink folder formula).
   Result   : 689,086 rows in total after the fix.
   ===================================================================== */

SELECT LEFT(source_file, 4)        AS year_folder,
       COUNT(DISTINCT source_file) AS files,
       COUNT(*)                    AS row_count
FROM stg.st60_raw
GROUP BY LEFT(source_file, 4)
ORDER BY 1;
