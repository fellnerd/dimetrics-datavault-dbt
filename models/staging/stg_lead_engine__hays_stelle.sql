{#
    Staging: stg_lead_engine__hays_stelle
    Quelle: base_lead_engine__hays_stelle_delta (nur neue Laeufe; Lead-Engine, source = 'hays')
    BK Stelle: stelle_bk (projekt_id) · BK Firma: firma_bk (normierter Firmenname, '-1' ohne Namen)
    Kollisionscode: hays (Segment 2 von dss_business_key, Teil aller Hash Keys)
    Hashes: hk_stelle -> hub_stelle · hk_firma -> hub_firma (via __firma) · hk_link_stelle_firma
            hd_stelle__hays -> sat_stelle__hays · hd_firma__hays -> sat_firma__hays
            hd_stelle_sichtung__hays -> sat_stelle_sichtung__hays
    Materialisierung: table, weil automate_dv.sat() die Quelle mehrfach liest (siehe stg_lead_engine__karriere_stelle).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(
    materialized='table',
    as_columnstore=false,
    post_hook=["{{ create_hash_index('hk_stelle') }}"]
) }}
{%- set yaml_metadata -%}
source_model: base_lead_engine__hays_stelle_delta
derived_columns:
  dss_record_source: "!lead-engine/hays"
  dss_load_date: "COALESCE(TRY_CAST(fetched_at AS DATETIME2), GETDATE())"
  dss_create_datetime: "CAST(GETDATE() AS DATETIME2)"
  dss_business_key: "CONCAT_WS('||', 'default', 'hays', ISNULL(LTRIM(RTRIM(CAST(stelle_bk AS NVARCHAR(MAX)))), '-1'))"
  collision_code: "!hays"
hashed_columns:
  hk_stelle: [collision_code, stelle_bk]
  hk_firma: [collision_code, firma_bk]
  hk_link_stelle_firma: [collision_code, stelle_bk, firma_bk]
  hd_stelle__hays:
    is_hashdiff: true
    columns: [titel, url, beschreibung, orte, region, branche, ist_volltext, ist_vermittler, vertragsart_text, beschaeftigungsart, veroeffentlicht_am, ort, land, ist_remote, remote_prozent, vertragsart, laufzeit_monate, start_text]
  hd_firma__hays:
    is_hashdiff: true
    columns: [firma_name, ist_vermittler]
  hd_stelle_sichtung__hays:
    is_hashdiff: true
    columns: [run_id, query_ids, profil_ids]
{%- endset -%}

{{ automate_dv.stage(**fromyaml(yaml_metadata)) }}
