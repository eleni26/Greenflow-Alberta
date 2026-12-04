/* =====================================================================
   GreenFlow Alberta | chk_01_rows_per_month.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Rows loaded per production month.
   Expected : 81 months (2020-01 to 2026-09), each ~8,000-9,500 rows.
              A missing month or an unusual count (0, or double) means a
              file failed or loaded twice.
   ===================================================================== */

SELECT LEFT(RIGHT(source_file, 11), 7) AS month,   -- '2020/ST60_2020-01.csv' -> '2020-01'
       COUNT(*)                         AS row_count
FROM stg.st60_raw
GROUP BY LEFT(RIGHT(source_file, 11), 7)
ORDER BY 1;
