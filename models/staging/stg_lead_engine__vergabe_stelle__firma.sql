{#
    FK-Staging: stg_lead_engine__vergabe_stelle__firma
    Speist hub_firma und sat_firma__vergabe aus stg_lead_engine__vergabe_stelle.
    dss_business_key bildet den Schluessel der Firma (nicht der Stelle).
    Dedupliziert je Firma und Lauf, damit der Satellit eine Zeile je Lauf bekommt.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(
    materialized='table',
    as_columnstore=false,
    post_hook=["{{ create_hash_index('hk_firma') }}"]
) }}
SELECT
    hk_firma,
    collision_code,
    firma_bk,
    CONCAT_WS('||', 'default', 'vergabe',
              ISNULL(LTRIM(RTRIM(CAST(firma_bk AS NVARCHAR(MAX)))), '-1')) AS dss_business_key,
    hd_firma__vergabe,
    firma_name,
    firmenbuchnummer,
    firma_ort,
    dss_create_datetime,
    dss_load_date,
    dss_record_source
FROM (
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY hk_firma, run_id ORDER BY dss_load_date, stelle_bk) AS rn
    FROM {{ ref('stg_lead_engine__vergabe_stelle') }} s
) x
WHERE rn = 1
