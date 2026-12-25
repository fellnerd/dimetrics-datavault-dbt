{#
    Satellite: sat_stelle__vergabe
    Parent Hub: hub_stelle
    Source: stg_lead_engine__vergabe_stelle
    Payload: Bekanntmachung (ID, Version, Art), Titel, Beschreibung, Auftraggeber, CPV, Verfahren, Frist, Veroeffentlichung, Laufzeit, Wert, Auftragnehmer (nur Firmen), TED-Nummer, URLs
    Version: 2026-12-25 V1.0 Initialversion
#}

{{ config(
    materialized='incremental',
    as_columnstore=false,
    meta={'apply_source_filter': true},
    post_hook=[
        "{{ create_hash_index('hk_stelle') }}",
        "{{ update_satellite_current_flag(this, 'hk_stelle') }}"
    ]
) }}

{%- set yaml_metadata -%}
source_model: "stg_lead_engine__vergabe_stelle"
src_pk: "hk_stelle"
src_hashdiff:
  source_column: "hd_stelle__vergabe"
  alias: "hashdiff"
src_payload:
  - vergabe_id
  - notice_version
  - art
  - titel
  - beschreibung
  - auftraggeber
  - auftraggeber_ort
  - cpv
  - verfahrensart
  - abgabefrist
  - veroeffentlicht_am
  - laufzeit_ende
  - laufzeit_monate
  - wert
  - waehrung
  - firma_name
  - firmenbuchnummer
  - firma_ort
  - ist_natuerliche_person
  - ted_nummer
  - unterlagen_url
  - url
src_extra_columns:
  - "dss_create_datetime"
src_ldts: "dss_load_date"
src_source: "dss_record_source"
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.sat(src_pk=metadata_dict["src_pk"],
                   src_hashdiff=metadata_dict["src_hashdiff"],
                   src_payload=metadata_dict["src_payload"],
                   src_extra_columns=metadata_dict["src_extra_columns"],
                   src_ldts=metadata_dict["src_ldts"],
                   src_source=metadata_dict["src_source"],
                   source_model=metadata_dict["source_model"]) }}
