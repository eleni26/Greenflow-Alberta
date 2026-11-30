/* =====================================================================
   GreenFlow Alberta | 03_build_star.sql
   Layer   : GOLD (star schema for Power BI)
   Purpose : Builds the dimensional model from silver.st60_battery_month.

                       gold.dim_date
                            | date_key
     gold.dim_operator -- gold.fact_battery_month -- gold.dim_battery
       operator_sk          (1 row = 1 battery, 1 month)   battery_sk
       (SCD Type 2)

   Design  : - Wide fact: one row per battery per month, volumes as columns
               (flaring intensity = flared / production stays a simple
               DIVIDE in DAX).
             - dim_operator = SCD Type 2. One row per continuous period an
               AER operator code used one name (46 codes renamed once, e.g.
               A2J6 Crescent Point -> Veren, April 2024). current_name holds
               the latest name, so visuals don't split renamed companies.
             - dim_battery = Type 1 (latest attributes). battery_code is the
               stable facility key (chk_08).
             - dim_date: one row per month, Jan 2020 - Dec 2030.
             - Surrogate keys via IDENTITY. The procedure does a full rebuild,
               so keys are renumbered each run (fine for a full Power BI
               refresh; a production system would load incrementally).
             - No FK constraints in SQL (TRUNCATE would fail). Relationships
               are defined in Power BI.
   Run     : Blocks 1-4 once. Block 5 after every Silver load
             (ADF will call it automatically).
   Checks  : checks/chk_12_fact_grain.sql (run BEFORE building),
             checks/chk_13_gold_reconcile.sql, checks/chk_14_dim_operator_scd2.sql
   ===================================================================== */

-- 1) Schema ---------------------------------------------------------------
CREATE SCHEMA gold;
GO

-- 2) Tables ---------------------------------------------------------------
CREATE TABLE gold.dim_date (
    date_key      INT          NOT NULL PRIMARY KEY,   -- 20250101
    month_start   DATE         NOT NULL,
    [year]        INT,
    quarter_num   INT,
    quarter_label CHAR(2),                             -- 'Q1'
    month_num     INT,
    month_name    NVARCHAR(10),                        -- 'January'
    month_short   CHAR(3),                             -- 'Jan'
    year_month    CHAR(7)                              -- '2025-01'
);
GO

CREATE TABLE gold.dim_operator (
    operator_sk    INT IDENTITY(1,1) PRIMARY KEY,      -- surrogate key: one per name version
    operator_code  NVARCHAR(10)  NOT NULL,             -- business key (AER code)
    operator_name  NVARCHAR(200),                      -- name in this version
    current_name   NVARCHAR(200),                      -- latest name (use this in visuals)
    version_no     INT,
    valid_from     DATE,
    valid_to       DATE,                               -- 9999-12-31 for the latest version
    is_current     BIT                                 -- latest known name (not "still active")
);
GO

CREATE TABLE gold.dim_battery (
    battery_sk        INT IDENTITY(1,1) PRIMARY KEY,   -- surrogate key
    battery_code      NVARCHAR(20) NOT NULL,           -- business key
    bty_subtype_code  NVARCHAR(10),
    bty_type_desc     NVARCHAR(100),
    field_centre      NVARCHAR(100),
    fld_area_code     NVARCHAR(20),
    bty_location      NVARCHAR(50),
    bty_location_edit NVARCHAR(50),
    licence_num       NVARCHAR(30),
    first_month       DATE,
    last_month        DATE
);
GO

CREATE TABLE gold.fact_battery_month (
    date_key          INT NOT NULL,
    operator_sk       INT NOT NULL,
    battery_sk        INT NOT NULL,
    oil_prod_m3       DECIMAL(18,2),
    oil_delivs_m3     DECIMAL(18,2),
    gas_prod_e3m3     DECIMAL(18,2),
    gas_receipt_e3m3  DECIMAL(18,2),
    lease_fuel_e3m3   DECIMAL(18,2),
    gas_flared_e3m3   DECIMAL(18,2),
    gas_vented_e3m3   DECIMAL(18,2),
    gas_delivs_e3m3   DECIMAL(18,2),
    wtr_prod_m3       DECIMAL(18,2),
    total_wells       INT
);
GO

-- 3) Fill dim_date (Jan 2020 - Dec 2030, 132 rows) ------------------------
WITH d AS (
    SELECT CAST('2020-01-01' AS DATE) AS m
    UNION ALL
    SELECT DATEADD(MONTH, 1, m) FROM d WHERE m < '2030-12-01'
)
INSERT INTO gold.dim_date
SELECT YEAR(m) * 10000 + MONTH(m) * 100 + 1,
       m,
       YEAR(m),
       DATEPART(QUARTER, m),
       'Q' + CAST(DATEPART(QUARTER, m) AS CHAR(1)),
       MONTH(m),
       DATENAME(MONTH, m),
       LEFT(DATENAME(MONTH, m), 3),
       CONVERT(CHAR(7), m, 126)
FROM d
OPTION (MAXRECURSION 200);
GO

-- 4) Build procedure -------------------------------------------------------
CREATE OR ALTER PROCEDURE gold.usp_build_star
AS
BEGIN
    SET NOCOUNT ON;

    TRUNCATE TABLE gold.fact_battery_month;
    TRUNCATE TABLE gold.dim_operator;
    TRUNCATE TABLE gold.dim_battery;

    /* ---- dim_operator: SCD Type 2 (gaps-and-islands) -------------------
       A new version starts whenever an operator code's name differs from
       the previous month. valid_to = day before the next version starts. */
    WITH cm AS (            -- one name per code per month
        SELECT operator_code, production_month, MAX(operator_name) AS operator_name
        FROM silver.st60_battery_month
        GROUP BY operator_code, production_month
    ),
    chg AS (                -- 1 when the name changed vs. previous month
        SELECT *,
               CASE WHEN operator_name = LAG(operator_name) OVER (PARTITION BY operator_code ORDER BY production_month)
                    THEN 0 ELSE 1 END AS is_new
        FROM cm
    ),
    grp AS (                -- running total of changes = version number
        SELECT *,
               SUM(is_new) OVER (PARTITION BY operator_code ORDER BY production_month
                                 ROWS UNBOUNDED PRECEDING) AS version_no
        FROM chg
    ),
    ver AS (
        SELECT operator_code, version_no,
               MIN(operator_name)    AS operator_name,
               MIN(production_month) AS valid_from
        FROM grp
        GROUP BY operator_code, version_no
    )
    INSERT INTO gold.dim_operator
        (operator_code, operator_name, current_name, version_no, valid_from, valid_to, is_current)
    SELECT operator_code,
           operator_name,
           FIRST_VALUE(operator_name) OVER (PARTITION BY operator_code ORDER BY version_no DESC),
           version_no,
           valid_from,
           ISNULL(DATEADD(DAY, -1, LEAD(valid_from) OVER (PARTITION BY operator_code ORDER BY version_no)),
                  '9999-12-31'),
           CASE WHEN LEAD(valid_from) OVER (PARTITION BY operator_code ORDER BY version_no) IS NULL
                THEN 1 ELSE 0 END
    FROM ver;

    /* ---- dim_battery: Type 1 (latest attributes) ----------------------- */
    WITH r AS (
        SELECT *,
               ROW_NUMBER()          OVER (PARTITION BY battery_code ORDER BY production_month DESC) AS rn,
               MIN(production_month) OVER (PARTITION BY battery_code) AS fm,
               MAX(production_month) OVER (PARTITION BY battery_code) AS lm
        FROM silver.st60_battery_month
    )
    INSERT INTO gold.dim_battery
        (battery_code, bty_subtype_code, bty_type_desc, field_centre, fld_area_code,
         bty_location, bty_location_edit, licence_num, first_month, last_month)
    SELECT battery_code, bty_subtype_code, bty_type_desc, field_centre, fld_area_code,
           bty_location, bty_location_edit, licence_num, fm, lm
    FROM r
    WHERE rn = 1;

    /* ---- fact: look up surrogate keys ---------------------------------- */
    INSERT INTO gold.fact_battery_month
        (date_key, operator_sk, battery_sk,
         oil_prod_m3, oil_delivs_m3, gas_prod_e3m3, gas_receipt_e3m3, lease_fuel_e3m3,
         gas_flared_e3m3, gas_vented_e3m3, gas_delivs_e3m3, wtr_prod_m3, total_wells)
    SELECT YEAR(s.production_month) * 10000 + MONTH(s.production_month) * 100 + 1,
           o.operator_sk,
           b.battery_sk,
           s.oil_prod_m3, s.oil_delivs_m3, s.gas_prod_e3m3, s.gas_receipt_e3m3, s.lease_fuel_e3m3,
           s.gas_flared_e3m3, s.gas_vented_e3m3, s.gas_delivs_e3m3, s.wtr_prod_m3, s.total_wells
    FROM silver.st60_battery_month s
    JOIN gold.dim_operator o
      ON o.operator_code = s.operator_code
     AND s.production_month BETWEEN o.valid_from AND o.valid_to   -- name version valid that month
    JOIN gold.dim_battery b
      ON b.battery_code = s.battery_code;
END;
GO

-- 5) Build the star schema ------------------------------------------------
EXEC gold.usp_build_star;
GO
