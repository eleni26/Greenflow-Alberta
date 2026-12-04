/* =====================================================================
   GreenFlow Alberta | chk_10_silver_rows.sql
   Layer    : SILVER (silver.st60_battery_month)
   Purpose  : Row count per year after cleaning, plus values that failed
              to convert to numbers.
   Expected : 689,005 rows in total (689,086 staging rows minus the 81
              units rows); 0 in both "not numeric" columns.
   Result   : 2020 103,802 | 2021 102,086 | 2022 103,659 | 2023 102,936 |
              2024 101,910 | 2025 100,637 | 2026 73,975 -> 689,005; 0 / 0.
   ===================================================================== */

SELECT YEAR(production_month)                                  AS yr,
       COUNT(*)                                                AS row_count,
       SUM(CASE WHEN oil_prod_m3     IS NULL THEN 1 ELSE 0 END) AS oil_not_numeric,
       SUM(CASE WHEN gas_flared_e3m3 IS NULL THEN 1 ELSE 0 END) AS flared_not_numeric
FROM silver.st60_battery_month
GROUP BY YEAR(production_month)
ORDER BY 1;
