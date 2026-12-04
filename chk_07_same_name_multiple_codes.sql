/* =====================================================================
   GreenFlow Alberta | chk_07_same_name_multiple_codes.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Operator names that appear under more than one operator code
              (possible re-registration of the same company).
   Finding  : 11 rows. 8 were a DATA-QUALITY BUG: the same code with and
              without leading zeros (Imperial 0007/7, Suncor 0054/54,
              Ovintiv 0026/26, Chevron, Murphy, Repsol, City of Medicine
              Hat, Northern Utilities). Fixed in Silver (FIX 1).
              3 genuine two-code operators remain: Notine Holdings,
              Novacor Exploration, Surat Energy.
   After fix: see chk_11_silver_code_fix.sql
   ===================================================================== */

WITH x AS (
    SELECT DISTINCT TRIM(REPLACE(Prop_7, '  ', ' ')) AS operator_name,
                    TRIM(Prop_6)                     AS operator_code
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'
)
SELECT operator_name,
       COUNT(*)                       AS code_count,
       STRING_AGG(operator_code, ', ') AS codes
FROM x
GROUP BY operator_name
HAVING COUNT(*) > 1
ORDER BY code_count DESC;
