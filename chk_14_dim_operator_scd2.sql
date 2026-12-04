/* =====================================================================
   GreenFlow Alberta | chk_14_dim_operator_scd2.sql
   Layer    : GOLD (gold.dim_operator)
   Purpose  : Show the SCD Type 2 history for operators with more than one
              name version.
   Expected : ~92 rows (46 codes x 2 versions); valid_to of version 1 = day
              before valid_from of version 2; latest version valid_to =
              9999-12-31 and is_current = 1; current_name identical on all
              versions of a code.
   Result   : 92 rows, 46 current. e.g. A2J6 Crescent Point Energy Corp.
              2020-01-01 -> 2024-03-31, Veren Inc. from 2024-04-01.
   Note     : is_current = latest known name, NOT "still active". Activity
              comes from the fact table / dim_battery.last_month.
   ===================================================================== */

SELECT operator_code, version_no, operator_name, current_name,
       valid_from, valid_to, is_current
FROM gold.dim_operator
WHERE operator_code IN (
    SELECT operator_code
    FROM gold.dim_operator
    GROUP BY operator_code
    HAVING COUNT(*) > 1
)
ORDER BY operator_code, version_no;
