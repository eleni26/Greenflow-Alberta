/* =====================================================================
   GreenFlow Alberta | chk_08_battery_operator_changes.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : How many batteries ever reported under more than one operator.
              Proves battery_code survives ownership changes, so it can
              be used as the stable facility key.
   Finding  : 4,127 of 16,869 batteries (24%) changed operator at least
              once and kept the same battery code.
   ===================================================================== */

WITH b AS (
    SELECT DISTINCT TRIM(Prop_4) AS battery_code,
                    TRIM(Prop_6) AS operator_code
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'
      AND NULLIF(TRIM(Prop_4), '') IS NOT NULL
)
SELECT COUNT(*)                                       AS batteries_total,
       SUM(CASE WHEN op_count > 1 THEN 1 ELSE 0 END)  AS batteries_with_operator_change
FROM (
    SELECT battery_code, COUNT(*) AS op_count
    FROM b
    GROUP BY battery_code
) x;
