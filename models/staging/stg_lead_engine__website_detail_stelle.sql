{#
    Staging: stg_lead_engine__website_detail_stelle
    Quelle: base_lead_engine__website_detail_delta (nur neue Laeufe; Lead-Engine, source = 'website', jobs[].detail)
    BK Stelle: stelle_bk (Domain|normalisierter Titel), Kollisionscode website (gleicher hk_stelle wie in stg_lead_engine__website_stelle).
    Hashes: hk_stelle -> hub_stelle (geladen ueber stg_lead_engine__website_stelle) · hd_stelle_detail__website -> sat_stelle__website_detail
    Materialisierung: table, weil automate_dv.sat() die Quelle mehrfach liest (siehe stg_lead_engine__website_stelle).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(
    materialized='table',
    as_columnstore=false,
    post_hook=["{{ create_hash_index('hk_stelle') }}"]
) }}
{%- set yaml_metadata -%}
source_model: base_lead_engine__website_detail_delta
derived_columns:
  dss_record_source: "!lead-engine/website_detail"
  dss_load_date: "COALESCE(TRY_CAST(fetched_at AS DATETIME2), GETDATE())"
  dss_create_datetime: "CAST(GETDATE() AS DATETIME2)"
  dss_business_key: "CONCAT_WS('||', 'default', 'website', ISNULL(LTRIM(RTRIM(CAST(stelle_bk AS NVARCHAR(MAX)))), '-1'))"
  collision_code: "!website"
hashed_columns:
  hk_stelle: [collision_code, stelle_bk]
  hd_stelle_detail__website:
    is_hashdiff: true
    columns: [text_art, beschreibung, veroeffentlicht_am, gueltig_bis, employment_type, plz, ort, region]
{%- endset -%}

{{ automate_dv.stage(**fromyaml(yaml_metadata)) }}
