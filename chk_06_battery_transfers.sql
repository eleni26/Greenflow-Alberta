/* =====================================================================
   GreenFlow Alberta | chk_06_battery_transfers.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Detect mergers / acquisitions / asset sales by following each
              battery month by month and flagging when its operator code
              changes. Lists months where 20+ batteries moved together.
   Reading  : - Hundreds move and the old code stops reporting -> merger
              - A block moves but the old code keeps reporting -> asset sale
   Finding  : e.g. 2022-01 Husky -> Cenovus (284), 2025-07 Torxen ->
              Canadian Natural (232), 2024-01 Bonavista -> Tourmaline (86),
              2025-05 Veren -> Whitecap (22).
              Repsol 0039 <-> 39 and Murphy 0063 <-> 63 were FAKE transfers
              caused by missing leading zeros (fixed in Silver).
   ===================================================================== */

WITH b AS (
    SELECT DISTINCT TRIM(Prop_4) AS battery_code,
           TRIM(Prop_6)          AS operator_code,
           CAST(LEFT(RIGHT(source_file, 11), 7) + '-01' AS DATE) AS m
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'
      AND NULLIF(TRIM(Prop_4), '') IS NOT NULL
),
t AS (
    SELECT battery_code, m, operator_code,
           LAG(operator_code) OVER (PARTITION BY battery_code ORDER BY m) AS prev_code
    FROM b
),
nm AS (
    SELECT TRIM(Prop_6) AS operator_code, MAX(TRIM(Prop_7)) AS any_name
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'
    GROUP BY TRIM(Prop_6)
)
SELECT t.m             AS transfer_month,
       t.prev_code     AS from_code, f.any_name AS from_name,
       t.operator_code AS to_code,   o.any_name AS to_name,
       COUNT(*)        AS batteries_moved
FROM t
LEFT JOIN nm f ON f.operator_code = t.prev_code
LEFT JOIN nm o ON o.operator_code = t.operator_code
WHERE t.prev_code IS NOT NULL
  AND t.prev_code <> t.operator_code
GROUP BY t.m, t.prev_code, f.any_name, t.operator_code, o.any_name
HAVING COUNT(*) >= 20
ORDER BY batteries_moved DESC;
