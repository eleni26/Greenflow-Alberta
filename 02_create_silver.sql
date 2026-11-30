/* =====================================================================
   GreenFlow Alberta | 02_create_silver.sql
   Layer   : SILVER (cleaned and validated)
   Purpose : Turns stg.st60_raw (raw text) into a clean, typed table:
             one row per battery per month.
   Cleaning applied (silver.usp_load_st60):
             - production_month built from the file name ('2020-01' -> 2020-01-01)
             - real column names, volumes as DECIMAL, wells as INT
             - drops the units row in every file (Prop_3 = 'CODE') and blank lines
             - FIX 1: restores leading zeros in operator codes ('7' -> '0007').
               Found by chk_07: some AER files dropped them, which split
               Imperial, Suncor, Ovintiv etc. into two operators.
             - FIX 2: collapses double spaces in operator names
             - trims spaces, empty strings -> NULL
   Run     : Blocks 1-3 once. Block 4 after every staging load
             (ADF will call the procedure automatically later).
   Checks  : checks/chk_10_silver_rows.sql, checks/chk_11_silver_code_fix.sql
   ===================================================================== */

-- 1) Schema ---------------------------------------------------------------
CREATE SCHEMA silver;
GO

-- 2) Clean table ----------------------------------------------------------
CREATE TABLE silver.st60_battery_month (
    production_month   DATE          NOT NULL,
    field_centre       NVARCHAR(100),
    bty_location       NVARCHAR(50),
    bty_location_edit  NVARCHAR(50),
    fld_area_code      NVARCHAR(20),
    battery_code       NVARCHAR(20)  NOT NULL,
    bty_subtype_code   NVARCHAR(10),
    operator_code      NVARCHAR(10),
    operator_name      NVARCHAR(200),
    oil_prod_m3        DECIMAL(18,2),
    oil_receipt_m3     DECIMAL(18,2),
    oil_op_inv_m3      DECIMAL(18,2),
    oil_cl_inv_m3      DECIMAL(18,2),
    oil_delivs_m3      DECIMAL(18,2),
    gas_prod_e3m3      DECIMAL(18,2),
    gas_receipt_e3m3   DECIMAL(18,2),
    lease_fuel_e3m3    DECIMAL(18,2),
    gas_flared_e3m3    DECIMAL(18,2),
    gas_vented_e3m3    DECIMAL(18,2),
    gas_m_diff_e3m3    DECIMAL(18,2),
    gas_delivs_e3m3    DECIMAL(18,2),
    wtr_prod_m3        DECIMAL(18,2),
    wtr_receipt_m3     DECIMAL(18,2),
    wtr_op_inv_m3      DECIMAL(18,2),
    wtr_cl_inv_m3      DECIMAL(18,2),
    wtr_m_diff_m3      DECIMAL(18,2),
    wtr_deliv_m3       DECIMAL(18,2),
    total_wells        INT,
    licence_num        NVARCHAR(30),
    bty_type_desc      NVARCHAR(100),
    source_file        NVARCHAR(400),
    load_ts            DATETIME2 DEFAULT SYSUTCDATETIME()
);
GO

-- 3) Cleaning procedure ---------------------------------------------------
CREATE OR ALTER PROCEDURE silver.usp_load_st60
AS
BEGIN
    SET NOCOUNT ON;
    TRUNCATE TABLE silver.st60_battery_month;

    INSERT INTO silver.st60_battery_month (
        production_month, field_centre, bty_location, bty_location_edit, fld_area_code,
        battery_code, bty_subtype_code, operator_code, operator_name,
        oil_prod_m3, oil_receipt_m3, oil_op_inv_m3, oil_cl_inv_m3, oil_delivs_m3,
        gas_prod_e3m3, gas_receipt_e3m3, lease_fuel_e3m3, gas_flared_e3m3, gas_vented_e3m3,
        gas_m_diff_e3m3, gas_delivs_e3m3,
        wtr_prod_m3, wtr_receipt_m3, wtr_op_inv_m3, wtr_cl_inv_m3, wtr_m_diff_m3, wtr_deliv_m3,
        total_wells, licence_num, bty_type_desc, source_file)
    SELECT
        CAST(LEFT(RIGHT(source_file, 11), 7) + '-01' AS DATE),
        NULLIF(TRIM(Prop_0), ''),
        NULLIF(TRIM(Prop_1), ''),
        NULLIF(TRIM(Prop_2), ''),
        NULLIF(TRIM(Prop_3), ''),
        TRIM(Prop_4),
        NULLIF(TRIM(Prop_5), ''),
        RIGHT('0000' + TRIM(Prop_6), 4),                                   -- FIX 1: restore leading zeros
        NULLIF(TRIM(REPLACE(REPLACE(Prop_7, '  ', ' '), '  ', ' ')), ''),  -- FIX 2: collapse double spaces
        TRY_CAST(Prop_8  AS DECIMAL(18,2)), TRY_CAST(Prop_9  AS DECIMAL(18,2)),
        TRY_CAST(Prop_10 AS DECIMAL(18,2)), TRY_CAST(Prop_11 AS DECIMAL(18,2)),
        TRY_CAST(Prop_12 AS DECIMAL(18,2)), TRY_CAST(Prop_13 AS DECIMAL(18,2)),
        TRY_CAST(Prop_14 AS DECIMAL(18,2)), TRY_CAST(Prop_15 AS DECIMAL(18,2)),
        TRY_CAST(Prop_16 AS DECIMAL(18,2)), TRY_CAST(Prop_17 AS DECIMAL(18,2)),
        TRY_CAST(Prop_18 AS DECIMAL(18,2)), TRY_CAST(Prop_19 AS DECIMAL(18,2)),
        TRY_CAST(Prop_20 AS DECIMAL(18,2)), TRY_CAST(Prop_21 AS DECIMAL(18,2)),
        TRY_CAST(Prop_22 AS DECIMAL(18,2)), TRY_CAST(Prop_23 AS DECIMAL(18,2)),
        TRY_CAST(Prop_24 AS DECIMAL(18,2)), TRY_CAST(Prop_25 AS DECIMAL(18,2)),
        TRY_CAST(Prop_26 AS INT),
        NULLIF(TRIM(Prop_27), ''),
        NULLIF(TRIM(Prop_28), ''),
        source_file
    FROM stg.st60_raw
    WHERE ISNULL(Prop_3, '') <> 'CODE'            -- drop the units row in each file
      AND NULLIF(TRIM(Prop_4), '') IS NOT NULL;   -- drop blank lines
END;
GO

-- 4) Run the cleaning -----------------------------------------------------
EXEC silver.usp_load_st60;
GO
