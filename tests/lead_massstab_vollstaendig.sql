{#- Gegenprobe zu lead_massstab_grenzen: Die View muss min(20, Zahl der zaehlenden Entscheidungen zu vorhandenen Gelegenheiten)
    Beispiele liefern. Faengt Filter, die versehentlich alles verwerfen; eine leere Liste besteht sonst jeden anderen Test. -#}
with soll as (
    select count(*) as anzahl
    from {{ ref('lead_gelegenheiten') }} g
    join {{ source('steuerung', 'gelegenheit_status') }} s on s.gelegenheit_id = g.gelegenheit_id{{ lead_engine_standard_profil('s', 'gelegenheit_status') }}
    where s.status in ('interessant', 'beworben', 'kontaktiert')
       or (s.status = 'kein_fit'{% if lead_engine_hat_spalte('gelegenheit_status', 'grund_art') %} and coalesce(s.grund_art, '') not in ('vergeben', 'keine_zeit'){% endif %})
),

ist as (
    select count(*) as anzahl from {{ ref('lead_massstab_v') }} where art = 'beispiel'
)

select ist.anzahl as beispiele, soll.anzahl as entscheidungen
from soll cross join ist
where ist.anzahl <> case when soll.anzahl > 20 then 20 else soll.anzahl end
