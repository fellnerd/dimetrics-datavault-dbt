{#
    Mart (publizierte View): lead_kontakt_offen_v
    Grain: 1 Zeile je Firma, fuer die der Claude-Job Ansprechpersonen suchen soll.
    Aufnahme: Gelegenheit in lead_gelegenheiten mit juengstem KI-Urteil A oder B, lead_typ B1/B2, firma_id vorhanden, weder im Suchprofil
      noch im Board als kein fit/erledigt markiert; Firma nicht gesperrt und in den letzten 30 Tagen nicht durchsucht (steuerung.kontakt_suche).
    Je Firma die beste dieser Gelegenheiten (A vor B, dann ki_score, dann vorscore); rang ordnet die Firmen nach derselben Reihenfolge.
    website: nur, wenn die Firma ueber ihre Domain zusammengefuehrt ist (master_firma_bk 'd:<Domain>'), sonst leer.
    Schluessel: firma_id (varchar, erste Spalte).
    Quellen: lead_gelegenheiten, lead_firmen, landing.lead_engine_ki_bewertung, steuerung.* (live)
    Version: 2026-12-25 V1.0 Erste Fassung
#}
{{ config(materialized='view', tags=['report']) }}

with ki as (   -- juengstes Urteil je Gelegenheit, live
    select x.gelegenheit_id, x.ki_einstufung, x.ki_score, x.ki_anlass, x.ki_begruendung
    from (select k.*, row_number() over (partition by k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn
          from {{ source('lead_engine', 'lead_engine_ki_bewertung') }} k) x
    where x.rn = 1
),

kandidat as (
    select
        g.firma_id, g.gelegenheit_id, g.titel, g.text, g.url, g.ort, g.bundesland, g.lead_typ, g.vorscore,
        g.groesse, g.mitarbeiter, g.firma_name,
        ki.ki_einstufung, ki.ki_score, ki.ki_anlass, ki.ki_begruendung,
        row_number() over (partition by g.firma_id
                           order by ki.ki_einstufung, ki.ki_score desc, g.vorscore desc, g.gelegenheit_id) as rn
    from {{ ref('lead_gelegenheiten') }} g
    join ki on ki.gelegenheit_id = g.gelegenheit_id
    left join {{ source('steuerung', 'gelegenheit_status') }} gs on gs.gelegenheit_id = g.gelegenheit_id{{ lead_engine_standard_profil('gs', 'gelegenheit_status') }}
    left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = g.firma_id
    where ki.ki_einstufung in ('A', 'B')
      and g.lead_typ in ('B1', 'B2')
      and g.firma_id is not null
      and coalesce(g.status, '') not in ('kein fit', 'erledigt')
      and coalesce(gs.status, 'neu') not in ('kein_fit', 'erledigt')
      -- CASE statt NOT (...): ohne Eintrag im Board ist der Status NULL, NOT (NULL) wuerde jede Zeile verwerfen
      and case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0
      and not exists (select 1 from {{ source('steuerung', 'kontakt_suche') }} s
                      where s.firma_id = g.firma_id and s.gesucht_am >= dateadd(day, -30, sysutcdatetime()))
)

select
    cast(k.firma_id as varchar(32))                                              as firma_id,
    cast(row_number() over (order by k.ki_einstufung, k.ki_score desc, k.vorscore desc, k.firma_id) as int) as rang,
    k.gelegenheit_id,
    k.titel, k.text, k.url, k.ort, k.bundesland,
    k.lead_typ, k.ki_einstufung, k.ki_score, k.ki_anlass, k.ki_begruendung,
    k.groesse, k.mitarbeiter,
    k.firma_name,
    f.geschaeftsfuehrung,
    case when f.master_firma_bk like 'd:%' then concat('https://', substring(f.master_firma_bk, 3, 400)) end as website,
    f.anzahl_gelegenheiten
from kandidat k
left join {{ ref('lead_firmen') }} f on f.firma_id = k.firma_id
where k.rn = 1
