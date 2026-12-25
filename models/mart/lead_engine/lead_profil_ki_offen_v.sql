{#
    Mart (publizierte View): lead_profil_ki_offen_v
    Arbeitsliste der KI-Bewertung je Suchprofil. Schluessel id = profil + '.' + gelegenheit_id.
    Aufnahme: vorscore >= 40 ohne Dubletten und grund 'neu' (kein Urteil) oder 'geaendert' (Inhalt seit dem Urteil geaendert), oder im Board
    'Neu bewerten' (grund 'angefordert'). Ohne im Board erledigte Gelegenheiten, gesperrte Firmen und inaktive Profile.
    Eine Aenderung des Profils (Kriterien) allein loest keine Neubewertung aus.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='view', tags=['report']) }}

with ki as (
    select x.profil, x.gelegenheit_id, x.bewertet_am
    from (select k.*, row_number() over (partition by k.profil, k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn
          from {{ source('lead_engine', 'lead_engine_profil_bewertung') }} k) x
    where x.rn = 1
),

auftrag as (
    select a.profil, a.gelegenheit_id, max(a.geaendert_am) as angefordert_am
    from {{ lead_engine_profil_tabelle('ki_auftrag', "cast(null as varchar(40)) as profil, cast(null as varchar(200)) as gelegenheit_id, cast(null as varchar(30)) as art, cast(null as datetime2(3)) as erledigt_am, cast(null as datetime2(3)) as geaendert_am") }} a
    where a.art = 'neu_bewerten' and a.erledigt_am is null
    group by a.profil, a.gelegenheit_id
)

select
    cast(concat(g.profil, '.', g.gelegenheit_id) as varchar(73))                 as id,
    g.profil,
    g.gelegenheit_id,
    g.vorscore, g.lead_typ,
    g.titel, g.url, g.text,
    g.firma_name, g.firma_id,
    g.ort, g.bundesland, g.ist_remote, g.veroeffentlicht_am,
    g.begruendung_kurz,
    case when ki.gelegenheit_id is null then 'neu'
         when a.angefordert_am > ki.bewertet_am then 'angefordert'
         else 'geaendert' end                                                    as grund,
    g.dss_load_date                                                              as datenstand_am
from {{ ref('lead_profil_gelegenheiten') }} g
join {{ ref('lead_profile_v') }} p on p.profil = g.profil
left join ki on ki.profil = g.profil and ki.gelegenheit_id = g.gelegenheit_id
left join auftrag a on a.profil = g.profil and a.gelegenheit_id = g.gelegenheit_id
left join {{ lead_engine_profil_tabelle('gelegenheit_status', "cast(null as varchar(40)) as profil, cast(null as varchar(200)) as gelegenheit_id, cast(null as varchar(20)) as status, cast(null as date) as wiedervorlage") }} gs
       on gs.profil = g.profil and gs.gelegenheit_id = g.gelegenheit_id
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = g.firma_id
where (   (g.vorscore >= 40 and g.ist_dublette = 0 and (ki.gelegenheit_id is null or g.inhalt_geaendert_am > ki.bewertet_am))
       or (a.angefordert_am is not null and (ki.gelegenheit_id is null or a.angefordert_am > ki.bewertet_am)))
  and coalesce(gs.status, 'neu') not in ('kein_fit', 'erledigt', 'beworben', 'kontaktiert')
  and case when gs.status = 'spaeter' and gs.wiedervorlage > cast(getdate() as date) then 1 else 0 end = 0
  and case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0
