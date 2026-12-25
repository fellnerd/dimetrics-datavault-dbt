{#
    Publizierte View fuer das Board: alte gelegenheit_id -> heutige gelegenheit_id (eine Zeile je alter ID).
    datenstand_am = Ladezeit der Tabelle; das Board zieht nur bei neuem Stand nach.
#}
{{ config(materialized='view', tags=['report']) }}

select
    alt_gelegenheit_id,
    gelegenheit_id,
    dss_load_date           as datenstand_am
from {{ ref('lead_gelegenheit_kennung') }}
