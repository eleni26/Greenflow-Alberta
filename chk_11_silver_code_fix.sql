/* =====================================================================
   GreenFlow Alberta | chk_11_silver_code_fix.sql
   Layer    : SILVER (silver.st60_battery_month)
   Purpose  : Confirm the leading-zero fix: same check as chk_07, on the
              cleaned table.
   Expected : Only the 3 genuine two-code operators.
   Result   : Notine Holdings Inc. (A778, A8ME), Novacor Exploration Ltd.
              (A7JM, A8RA), Surat Energy Inc. (A8EE, 0ND1). Fix confirmed.
   ===================================================================== */

WITH x AS (
    SELECT DISTINCT operator_name, operator_code
    FROM silver.st60_battery_month
)
SELECT operator_name,
       COUNT(*)                       AS code_count,
       STRING_AGG(operator_code, ', ') AS codes
FROM x
GROUP BY operator_name
HAVING COUNT(*) > 1;
