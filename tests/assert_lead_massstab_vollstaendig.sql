{#- Gegenprobe zu assert_lead_massstab_grenzen: Die View muss min(20, Zahl der zaehlenden Entscheidungen zu vorhandenen Gelegenheiten)
    Beispiele liefern. Faengt Filter, die versehentlich alles verwerfen; eine leere Liste besteht sonst jeden anderen Test.
    Haben alte und heutige gelegenheit_id einen Status, gilt der juengste. -#}
with status_heute as (
    select coalesce(kz.gelegenheit_id, s.gelegenheit_id) as gelegenheit_id,
           case when s.status in ('interessant', 'beworben', 'kontaktiert')
                  or (s.status = 'kein_fit'{% if lead_engine_hat_spalte('gelegenheit_status', 'grund_art') %} and coalesce(s.grund_art, '') not in ('vergeben', 'keine_zeit'){% endif %})
                then 1 else 0 end as zaehlt,
           row_number() over (partition by coalesce(kz.gelegenheit_id, s.gelegenheit_id) order by s.geaendert_am desc, s.gelegenheit_id) as rn
    from {{ source('steuerung', 'gelegenheit_status') }} s
    left join {{ ref('lead_gelegenheit_kennung') }} kz on kz.alt_gelegenheit_id = s.gelegenheit_id
    where 1 = 1{{ lead_engine_standard_profil('s', 'gelegenheit_status') }}{{ lead_engine_ohne_nachzug_rest('s') }}
),

soll as (
    select count(*) as anzahl
    from status_heute s
    join {{ ref('bv_gelegenheit_score') }} g on g.cluster_key = s.gelegenheit_id
    where s.rn = 1 and s.zaehlt = 1
),

ist as (
    select count(*) as anzahl from {{ ref('lead_massstab_v') }} where art = 'beispiel'
)

select ist.anzahl as beispiele, soll.anzahl as entscheidungen
from soll cross join ist
where ist.anzahl <> case when soll.anzahl > 20 then 20 else soll.anzahl end
