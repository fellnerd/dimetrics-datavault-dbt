{#- lead_massstab_v: hoechstens 20 Beispiele, Auszug hoechstens 600 Zeichen, ein Stand, Widerspruch passt zu Entscheidung und Urteil,
    und kein Beispiel ohne zaehlende Entscheidung (Status, ab grund_art ohne 'vergeben' und 'keine_zeit') im Standardprofil. -#}
with m as (select * from {{ ref('lead_massstab_v') }})

select massstab_id, 'mehr als 20 Beispiele' as grund
from m where art = 'beispiel' and rang > 20
union all
select massstab_id, 'Auszug zu lang' from m where art = 'beispiel' and datalength(text) > 1200
union all
select min(massstab_id), 'mehr als ein Stand' from m having count(distinct stand) > 1
union all
select massstab_id, 'Widerspruch falsch'
from m
where ist_widerspruch <> case when (entscheidung = 'passt' and ki_einstufung = 'X')
                                or (entscheidung = 'passt_nicht' and ki_einstufung in ('A', 'B')) then 1 else 0 end
union all
select m.massstab_id, 'keine zaehlende Entscheidung'
from m
where m.art = 'beispiel'
  and not exists (select 1 from {{ source('steuerung', 'gelegenheit_status') }} s
                  left join {{ ref('lead_gelegenheit_kennung') }} kz on kz.alt_gelegenheit_id = s.gelegenheit_id
                  where concat('b-', coalesce(kz.gelegenheit_id, s.gelegenheit_id)) = m.massstab_id
                    -- der juengste Status, falls alte und heutige ID einen haben
                    and not exists (select 1 from {{ source('steuerung', 'gelegenheit_status') }} n
                                    left join {{ ref('lead_gelegenheit_kennung') }} kn on kn.alt_gelegenheit_id = n.gelegenheit_id
                                    where concat('b-', coalesce(kn.gelegenheit_id, n.gelegenheit_id)) = m.massstab_id
                                      and n.geaendert_am > s.geaendert_am{{ lead_engine_standard_profil('n', 'gelegenheit_status') }}{{ lead_engine_ohne_nachzug_rest('n') }}){{ lead_engine_standard_profil('s', 'gelegenheit_status') }}{{ lead_engine_ohne_nachzug_rest('s') }}
                    and (   (m.entscheidung = 'passt' and s.status in ('interessant', 'beworben', 'kontaktiert'))
                         or (m.entscheidung = 'passt_nicht' and s.status = 'kein_fit'{% if lead_engine_hat_spalte('gelegenheit_status', 'grund_art') %}
                             and coalesce(s.grund_art, '') not in ('vergeben', 'keine_zeit'){% endif %})))
