/* =====================================================================
   GreenFlow Alberta | chk_09_location_benchmark.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Test whether the legal land location (bty_location) could be
              a unique benchmark for facilities.
   Finding  : 2,575 locations hold more than one battery code (mostly 2,
              up to 12). Several facilities on one quarter-section is normal,
              so location is an ATTRIBUTE, not a key. battery_code stays
              the facility identifier.
   ===================================================================== */

WITH b AS (
    SELECT DISTINCT TRIM(Prop_1) AS bty_location,
                    TRIM(Prop_4) AS battery_code
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'
      AND NULLIF(TRIM(Prop_4), '') IS NOT NULL
)
SELECT bty_location,
       COUNT(*)                       AS battery_codes,
       STRING_AGG(battery_code, ', ')  AS codes
FROM b
GROUP BY bty_location
HAVING COUNT(*) > 1
ORDER BY battery_codes DESC;
