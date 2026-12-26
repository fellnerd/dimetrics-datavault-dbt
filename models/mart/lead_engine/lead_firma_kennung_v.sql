{#
    Publizierte View fuer das Board: alte firma_id -> heutige firma_id (eine Zeile je alter Kennung).
    datenstand_am = Ladezeit der Tabelle; das Board zieht nur bei neuem Stand nach.
#}
{{ config(materialized='view', tags=['report']) }}

select
    alt_firma_id,
    firma_id,
    min(alt_art)            as alt_art,
    max(dss_load_date)      as datenstand_am
from {{ ref('lead_firma_kennung') }}
group by alt_firma_id, firma_id
