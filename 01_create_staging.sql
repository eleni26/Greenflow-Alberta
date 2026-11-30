/* =====================================================================
   GreenFlow Alberta | 01_create_staging.sql
   Layer   : BRONZE (staging in SQL)
   Purpose : Landing table for the raw AER ST60 monthly CSVs.
             ADF pipeline PL_Load_Staging copies every CSV from
             raw/st60/archive/<year>/ into this table, unchanged.
   Notes   : - All columns are text on purpose: Bronze keeps the data
               exactly as published. Typing/cleaning happens in Silver.
             - Columns are named Prop_0..Prop_28 because that is what ADF
               calls the columns of a CSV loaded without a header row, so
               ADF maps them automatically.
             - source_file is filled by ADF ($$FILEPATH), e.g.
               '2020/ST60_2020-01.csv'.
   Run     : Once. In the portal Query editor, run each block separately
             (the editor does not accept GO).
   ===================================================================== */

CREATE SCHEMA stg;
GO

CREATE TABLE stg.st60_raw (
    Prop_0  NVARCHAR(200), Prop_1  NVARCHAR(200), Prop_2  NVARCHAR(200), Prop_3  NVARCHAR(200),
    Prop_4  NVARCHAR(200), Prop_5  NVARCHAR(200), Prop_6  NVARCHAR(200), Prop_7  NVARCHAR(200),
    Prop_8  NVARCHAR(200), Prop_9  NVARCHAR(200), Prop_10 NVARCHAR(200), Prop_11 NVARCHAR(200),
    Prop_12 NVARCHAR(200), Prop_13 NVARCHAR(200), Prop_14 NVARCHAR(200), Prop_15 NVARCHAR(200),
    Prop_16 NVARCHAR(200), Prop_17 NVARCHAR(200), Prop_18 NVARCHAR(200), Prop_19 NVARCHAR(200),
    Prop_20 NVARCHAR(200), Prop_21 NVARCHAR(200), Prop_22 NVARCHAR(200), Prop_23 NVARCHAR(200),
    Prop_24 NVARCHAR(200), Prop_25 NVARCHAR(200), Prop_26 NVARCHAR(200), Prop_27 NVARCHAR(200),
    Prop_28 NVARCHAR(200),
    source_file NVARCHAR(400),
    load_ts     DATETIME2 DEFAULT SYSUTCDATETIME()
);
GO

/* Column map (Prop_n -> ST60 column), used by 02_create_silver.sql:
   0 FIELD CENTRE        1 BTY LOCATION      2 BTY LOCATION EDIT   3 FLD/AREA CODE
   4 BATTERY CODE        5 BTY TYPE CODE     6 OPER CODE           7 OPERATOR NAME
   8 OIL PROD (m3)       9 OIL RECEIPT      10 OIL OP INV         11 OIL CL INV
  12 OIL DELIVS         13 GAS PROD (e3m3)  14 GAS RECEIPT        15 LEASE FUEL
  16 GAS FLARED         17 GAS VENTED       18 GAS M DIFF         19 GAS DELIVS
  20 WTR PROD (m3)      21 WTR RECEIPT      22 WTR OP INV         23 WTR CL INV
  24 WTR M DIFF         25 WTR DELIV        26 TOTAL # WELLS      27 LICENCE NUM
  28 BTY DESCRIPTION
*/
