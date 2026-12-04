/* =====================================================================
   GreenFlow Alberta | chk_13_gold_reconcile.sql
   Layer    : GOLD vs SILVER
   Purpose  : Reconcile the fact table with Silver. Every row must find its
              operator version and battery; no volumes lost or duplicated.
   Expected : Identical row counts and totals on both rows.
   Result   : silver 689,005 | 4,764,380.70 flared | 763,949,393.10 oil
              gold   689,005 | 4,764,380.70 flared | 763,949,393.10 oil
   ===================================================================== */

SELECT 'silver'             AS layer,
       COUNT(*)             AS row_count,
       SUM(gas_flared_e3m3) AS total_flared,
       SUM(oil_prod_m3)     AS total_oil
FROM silver.st60_battery_month
UNION ALL
SELECT 'gold', COUNT(*), SUM(gas_flared_e3m3), SUM(oil_prod_m3)
FROM gold.fact_battery_month;
