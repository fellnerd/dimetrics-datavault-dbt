{#
    Staging: stg_lead_engine__vergabe_stelle
    Quelle: base_lead_engine__vergabe_stelle_delta (nur neue Laeufe; Lead-Engine, source = 'vergabe')
    BK Stelle: stelle_bk (vergabe_id, bei Zuschlaegen je Auftragnehmer) · BK Firma: firma_bk (Auftragnehmer eines Zuschlags: FN, sonst normierter Name; sonst '-1')
    Kollisionscode: vergabe (Segment 2 von dss_business_key, Teil aller Hash Keys)
    Hashes: hk_stelle -> hub_stelle · hk_firma -> hub_firma (via __firma) · hk_link_stelle_firma
            hd_stelle__vergabe -> sat_stelle__vergabe · hd_firma__vergabe -> sat_firma__vergabe
            hd_stelle_sichtung__vergabe -> sat_stelle_sichtung__vergabe
    Materialisierung: table, weil automate_dv.sat() die Quelle mehrfach liest (siehe stg_lead_engine__karriere_stelle).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(
    materialized='table',
    as_columnstore=false,
    post_hook=["{{ create_hash_index('hk_stelle') }}"]
) }}
{%- set yaml_metadata -%}
source_model: base_lead_engine__vergabe_stelle_delta
derived_columns:
  dss_record_source: "!lead-engine/vergabe"
  dss_load_date: "COALESCE(TRY_CAST(fetched_at AS DATETIME2), GETDATE())"
  dss_create_datetime: "CAST(GETDATE() AS DATETIME2)"
  dss_business_key: "CONCAT_WS('||', 'default', 'vergabe', ISNULL(LTRIM(RTRIM(CAST(stelle_bk AS NVARCHAR(MAX)))), '-1'))"
  collision_code: "!vergabe"
hashed_columns:
  hk_stelle: [collision_code, stelle_bk]
  hk_firma: [collision_code, firma_bk]
  hk_link_stelle_firma: [collision_code, stelle_bk, firma_bk]
  hd_stelle__vergabe:
    is_hashdiff: true
    columns: [vergabe_id, notice_version, art, titel, beschreibung, auftraggeber, auftraggeber_ort, cpv, verfahrensart, abgabefrist, veroeffentlicht_am, laufzeit_ende, laufzeit_monate, wert, waehrung, firma_name, firmenbuchnummer, firma_ort, ist_natuerliche_person, ted_nummer, unterlagen_url, url]
  hd_firma__vergabe:
    is_hashdiff: true
    columns: [firma_name, firmenbuchnummer, firma_ort]
  hd_stelle_sichtung__vergabe:
    is_hashdiff: true
    columns: [run_id, query_ids, profil_ids]
{%- endset -%}

{{ automate_dv.stage(**fromyaml(yaml_metadata)) }}
