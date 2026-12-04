/* =====================================================================
   GreenFlow Alberta | chk_03_units_rows.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Count the units row ('CODE', '(M3)', '(1000 M3)'...) that sits
              under the header in each AER file. Staging skips only 2 lines
              (Run Date + header), so this row is loaded and must be
              removed in Silver.
   Expected : 12 per year (2020-2025), 9 for 2026 = 81 in total
              (one per file).
   ===================================================================== */

SELECT LEFT(source_file, 4) AS year_folder,
       COUNT(*)             AS units_rows
FROM stg.st60_raw
WHERE Prop_3 = 'CODE'
GROUP BY LEFT(source_file, 4)
ORDER BY 1;
