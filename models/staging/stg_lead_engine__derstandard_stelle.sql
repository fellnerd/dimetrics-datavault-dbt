{#
    Staging: stg_lead_engine__derstandard_stelle
    Quelle: base_lead_engine__derstandard_stelle_delta (nur neue Laeufe; Lead-Engine, source = 'derstandard')
    BK Stelle: stelle_bk (stelle_id) · BK Firma: firma_bk (normierter Firmenname, '-1' ohne Namen)
    Kollisionscode: derstandard (Segment 2 von dss_business_key, Teil aller Hash Keys)
    Hashes: hk_stelle -> hub_stelle · hk_firma -> hub_firma (via __firma) · hk_link_stelle_firma
            hd_stelle__derstandard -> sat_stelle__derstandard · hd_firma__derstandard -> sat_firma__derstandard
            hd_stelle_sichtung__derstandard -> sat_stelle_sichtung__derstandard
    Materialisierung: table, weil automate_dv.sat() die Quelle mehrfach liest (siehe stg_lead_engine__karriere_stelle).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(
    materialized='table',
    as_columnstore=false,
    post_hook=["{{ create_hash_index('hk_stelle') }}"]
) }}
{%- set yaml_metadata -%}
source_model: base_lead_engine__derstandard_stelle_delta
derived_columns:
  dss_record_source: "!lead-engine/derstandard"
  dss_load_date: "COALESCE(TRY_CAST(fetched_at AS DATETIME2), GETDATE())"
  dss_create_datetime: "CAST(GETDATE() AS DATETIME2)"
  dss_business_key: "CONCAT_WS('||', 'default', 'derstandard', ISNULL(LTRIM(RTRIM(CAST(stelle_bk AS NVARCHAR(MAX)))), '-1'))"
  collision_code: "!derstandard"
hashed_columns:
  hk_stelle: [collision_code, stelle_bk]
  hk_firma: [collision_code, firma_bk]
  hk_link_stelle_firma: [collision_code, stelle_bk, firma_bk]
  hd_stelle__derstandard:
    is_hashdiff: true
    columns: [titel, url, beschreibung, orte, schlagworte, branchen, beschaeftigungsarten, bewerbungsart, veroeffentlicht_am, geaendert_am, ablauf_am, ort, plz, region, land, ist_remote, ist_homeoffice, vertragsart, gehalt_min, gehalt_intervall]
  hd_firma__derstandard:
    is_hashdiff: true
    columns: [firma_name]
  hd_stelle_sichtung__derstandard:
    is_hashdiff: true
    columns: [run_id, query_ids, profil_ids]
{%- endset -%}

{{ automate_dv.stage(**fromyaml(yaml_metadata)) }}
