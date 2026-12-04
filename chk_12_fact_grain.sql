/* =====================================================================
   GreenFlow Alberta | chk_12_fact_grain.sql
   Layer    : SILVER (silver.st60_battery_month), run BEFORE building Gold
   Purpose  : Confirm the fact grain: exactly one row per battery per month.
   Expected : No rows returned.
   Result   : No rows. Grain confirmed.
   ===================================================================== */

SELECT TOP 20 production_month, battery_code, COUNT(*) AS rows_found
FROM silver.st60_battery_month
GROUP BY production_month, battery_code
HAVING COUNT(*) > 1
ORDER BY rows_found DESC;
