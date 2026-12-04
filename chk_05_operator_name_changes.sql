/* =====================================================================
   GreenFlow Alberta | chk_05_operator_name_changes.sql
   Layer    : BRONZE (stg.st60_raw)
   Purpose  : Operator codes that reported under more than one name, with
              the period each name was used (oldest first).
              This is the input for dim_operator SCD Type 2.
   Finding  : 46 codes changed name exactly once (~92 rows), e.g.
              A2J6 Crescent Point Energy Corp. -> Veren Inc.,
              0YH6 TransGlobe -> Vaalco, A8HW Gran Tierra Canada -> i3 Energy.
              Mostly real renames or takeovers of the whole legal entity;
              a few are legal-form changes only (Inc. -> ULC).
   ===================================================================== */

WITH names AS (
    SELECT TRIM(Prop_6)                     AS operator_code,
           TRIM(REPLACE(Prop_7, '  ', ' ')) AS operator_name,
           LEFT(RIGHT(source_file, 11), 7)  AS ym
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'
),
changed AS (
    SELECT operator_code
    FROM names
    GROUP BY operator_code
    HAVING COUNT(DISTINCT operator_name) > 1
)
SELECT n.operator_code,
       n.operator_name,
       MIN(n.ym) AS first_month,
       MAX(n.ym) AS last_month
FROM names n
JOIN changed c ON c.operator_code = n.operator_code
GROUP BY n.operator_code, n.operator_name
ORDER BY n.operator_code, first_month;
