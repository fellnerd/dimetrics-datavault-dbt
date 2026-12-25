{#
    Mart (publizierte View): lead_kontakt_offen_v
    Grain: 1 Zeile je Firma, fuer die der Claude-Job Ansprechpersonen suchen soll.
    Aufnahme (grund 'neu'): Gelegenheit in lead_gelegenheiten mit juengstem KI-Urteil A oder B (lead_typ B1/B2) oder mit Urteil A
      (lead_typ A2, Projekt ueber Vermittler), firma_id vorhanden, weder im
      Suchprofil noch im Board als kein fit/erledigt markiert; Firma nicht gesperrt und in den letzten 30 Tagen nicht durchsucht (steuerung.kontakt_suche).
    Aufnahme (grund 'angefordert'): offener Auftrag kontakte_suchen im Board (erledigt_am leer, keine Suche seit erstellt_am), unabhaengig von
      Urteil, lead_typ, Status und 30-Tage-Sperre, auch ohne aktuelle Gelegenheit (Lead-Felder leer). Gesperrte Firmen nie.
    Je Firma die beste Gelegenheit (bei 'neu': Projekt ueber Vermittler zuerst, dann A vor B, Alter der Anzeige, ki_score, vorscore; bei
      'angefordert' zuerst nicht abgelehnte, dann A2 mit Urteil A, dann B1/B2, dann Urteil, Alter der Anzeige, ki_score, vorscore). rang: angeforderte Firmen zuerst (aeltester Auftrag
      zuerst), danach recruiter vor fach, A vor B, Anzeige bis 14 Tage vor bis 60 Tagen vor aelteren, ki_score, vorscore.
    such_art: 'recruiter' (lead_typ A2: gesucht wird, wer das Projekt besetzt) oder 'fach' (alle anderen).
    website: Domain der Firma, wenn der Master 'd:<Domain>' ist oder bei Master 'fn:' eine Domain bekannt ist (lead_firmen.domain); sonst die
      juengste nicht verworfene Website aus steuerung.firma_angabe (von der Einzelpruefung gefunden). Ein im Board mit "Stimmt nicht" verworfener
      Wert gilt fuer die Firma auch dann nicht, wenn er erneut gemeldet wird. Ohne die Tabelle (vor Board-Migration 014) entfaellt der Rueckfall.
    bekannte_kontakte: vorhandene Ansprechpersonen der Firma (Standardprofil), "Name (Profil-Adresse) | ...", auf 4.000 Zeichen gekuerzt.
    Ohne Spalte steuerung.ki_auftrag.erstellt_am (vor Board-Migration 009): keine Auftraege, grund 'neu', auftrag_id, auftrag_hinweis und
      bekannte_kontakte leer; nach der Migration ist ein dbt-Lauf noetig.
    Schluessel: firma_id (varchar, erste Spalte).
    Quellen: lead_gelegenheiten, lead_firmen, landing.lead_engine_ki_bewertung, steuerung.* (live)
    Version: 2026-12-26 V1.4 website ersatzweise aus steuerung.firma_angabe
    Version: 2026-12-25 V1.3 Recruiter-Suche (A2 mit Urteil A), Spalte such_art, frische Anzeigen zuerst
    Version: 2026-12-25 V1.1 Einzelpruefung aus dem Board: Auftraege, grund, bekannte_kontakte, website auch bei Master 'fn:'
    Version: 2026-12-25 V1.0 Erste Fassung
    Version: 2026-12-25 V1.2 Urteile alter gelegenheit_id zaehlen mit (Macro lead_engine_ki_urteile)
#}
{{ config(materialized='view', tags=['report']) }}

{#- Board-Migration 009: Auftraege mit erstellt_am -#}
{%- set mit_auftraegen = lead_engine_hat_spalte('ki_auftrag', 'erstellt_am') %}
{#- Board-Migration 014: von Claude gefundene Firmenangaben -#}
{%- set mit_angaben = lead_engine_hat_spalte('firma_angabe', 'firma_id') %}

{#- Alter der Anzeige: 0 = bis 14 Tage, 1 = bis 60 Tage, 2 = aelter oder unbekannt -#}
{%- set alter_stufe = "case when g.veroeffentlicht_am >= dateadd(day, -14, cast(getdate() as date)) then 0 when g.veroeffentlicht_am >= dateadd(day, -60, cast(getdate() as date)) then 1 else 2 end" %}

with ki as (   -- juengstes Urteil je Gelegenheit, live
    select x.gelegenheit_id, x.ki_einstufung, x.ki_score, x.ki_anlass, x.ki_begruendung
    from (select k.*, row_number() over (partition by k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn
          from {{ lead_engine_ki_urteile() }} k) x
    where x.rn = 1
),

kandidat as (
    select
        g.firma_id, g.gelegenheit_id, g.titel, g.text, g.url, g.ort, g.bundesland, g.lead_typ, g.vorscore,
        g.groesse, g.mitarbeiter, g.firma_name,
        ki.ki_einstufung, ki.ki_score, ki.ki_anlass, ki.ki_begruendung,
        {{ alter_stufe }} as alter_stufe,
        row_number() over (partition by g.firma_id
                           order by case when g.lead_typ = 'A2' then 0 else 1 end, ki.ki_einstufung, {{ alter_stufe }},
                                    ki.ki_score desc, g.vorscore desc, g.gelegenheit_id) as rn
    from {{ ref('lead_gelegenheiten') }} g
    join ki on ki.gelegenheit_id = g.gelegenheit_id
    left join {{ source('steuerung', 'gelegenheit_status') }} gs on gs.gelegenheit_id = g.gelegenheit_id{{ lead_engine_standard_profil('gs', 'gelegenheit_status') }}
    left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = g.firma_id
    where ((g.lead_typ in ('B1', 'B2') and ki.ki_einstufung in ('A', 'B'))
           or (g.lead_typ = 'A2' and ki.ki_einstufung = 'A'))
      and g.firma_id is not null
      and coalesce(g.status, '') not in ('kein fit', 'erledigt')
      and coalesce(gs.status, 'neu') not in ('kein_fit', 'erledigt')
      -- CASE statt NOT (...): ohne Eintrag im Board ist der Status NULL, NOT (NULL) wuerde jede Zeile verwerfen
      and case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0
      and not exists (select 1 from {{ source('steuerung', 'kontakt_suche') }} s
                      where s.firma_id = g.firma_id and s.gesucht_am >= dateadd(day, -30, sysutcdatetime()))
){% if mit_angaben %},

angabe_website as (   -- juengste nicht verworfene Website je Firma
    select x.firma_id, x.wert
    from (select a.firma_id, a.wert, row_number() over (partition by a.firma_id order by a.stand desc, a.angabe_id desc) as rn
          from {{ source('steuerung', 'firma_angabe') }} a
          where a.art = 'website'
            and not exists (select 1 from {{ source('steuerung', 'firma_angabe') }} v
                            where v.firma_id = a.firma_id and v.art = a.art and v.wert = a.wert and v.verworfen_am is not null)) x
    where x.rn = 1
){% endif %}{% if mit_auftraegen %},

auftrag as (   -- offene Suchauftraege aus dem Board, je Firma der aelteste
    select x.firma_id, x.auftrag_id, x.hinweis, x.erstellt_am
    from (select a.firma_id, a.auftrag_id, a.kommentar as hinweis, a.erstellt_am,
                 row_number() over (partition by a.firma_id order by a.erstellt_am, a.auftrag_id) as rn
          from {{ source('steuerung', 'ki_auftrag') }} a
          left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = a.firma_id
          where a.art = 'kontakte_suchen' and a.firma_id is not null and a.erledigt_am is null{{ lead_engine_standard_profil('a', 'ki_auftrag') }}
            and not exists (select 1 from {{ source('steuerung', 'kontakt_suche') }} s
                            where s.firma_id = a.firma_id and s.gesucht_am >= a.erstellt_am)
            and case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0) x
    where x.rn = 1
),

bekannt as (   -- vorhandene Ansprechpersonen je Firma: die Suche soll andere finden
    select c.firma_id,
           cast(left(string_agg(cast(concat(c.name, case when c.linkedin_url is not null then concat(' (', c.linkedin_url, ')') end) as nvarchar(max)), ' | ')
                     within group (order by c.kontakt_id), 4000) as nvarchar(4000)) as bekannte_kontakte,
           max(c.firma_name) as firma_name
    from {{ source('steuerung', 'kontakt') }} c
    where 1 = 1{{ lead_engine_standard_profil('c', 'kontakt') }}
    group by c.firma_id
),

angefordert as (   -- beste Gelegenheit der angeforderten Firma, falls eine da ist
    select
        a.firma_id, a.auftrag_id, a.hinweis, a.erstellt_am,
        g.gelegenheit_id, g.titel, g.text, g.url, g.ort, g.bundesland, g.lead_typ, g.vorscore,
        g.groesse, g.mitarbeiter, g.firma_name,
        ki.ki_einstufung, ki.ki_score, ki.ki_anlass, ki.ki_begruendung,
        {{ alter_stufe }} as alter_stufe,
        row_number() over (partition by a.firma_id
                           order by case when coalesce(g.status, '') in ('kein fit', 'erledigt') or coalesce(gs.status, 'neu') in ('kein_fit', 'erledigt') then 1 else 0 end,
                                    case when g.lead_typ = 'A2' and ki.ki_einstufung = 'A' then 0 when g.lead_typ in ('B1', 'B2') then 1 else 2 end,
                                    coalesce(ki.ki_einstufung, 'Z'), {{ alter_stufe }}, ki.ki_score desc, g.vorscore desc, g.gelegenheit_id) as rn
    from auftrag a
    left join {{ ref('lead_gelegenheiten') }} g on g.firma_id = a.firma_id
    left join ki on ki.gelegenheit_id = g.gelegenheit_id
    left join {{ source('steuerung', 'gelegenheit_status') }} gs on gs.gelegenheit_id = g.gelegenheit_id{{ lead_engine_standard_profil('gs', 'gelegenheit_status') }}
),

zeile as (
    select
        k.firma_id, k.gelegenheit_id, k.titel, k.text, k.url, k.ort, k.bundesland, k.lead_typ, k.vorscore,
        k.groesse, k.mitarbeiter, k.firma_name,
        k.ki_einstufung, k.ki_score, k.ki_anlass, k.ki_begruendung, k.alter_stufe,
        cast('neu' as varchar(12)) as grund, cast(null as bigint) as auftrag_id, cast(null as nvarchar(1000)) as hinweis,
        cast(null as datetime2(3)) as erstellt_am
    from kandidat k
    where k.rn = 1 and not exists (select 1 from auftrag a where a.firma_id = k.firma_id)
    union all
    select
        x.firma_id, x.gelegenheit_id, x.titel, x.text, x.url, x.ort, x.bundesland, x.lead_typ, x.vorscore,
        x.groesse, x.mitarbeiter, x.firma_name,
        x.ki_einstufung, x.ki_score, x.ki_anlass, x.ki_begruendung, x.alter_stufe,
        cast('angefordert' as varchar(12)), x.auftrag_id, x.hinweis, x.erstellt_am
    from angefordert x
    where x.rn = 1
){% endif %}

select
    cast(k.firma_id as varchar(32))                                              as firma_id,
    cast(row_number() over (order by {% if mit_auftraegen %}case when k.auftrag_id is null then 1 else 0 end, k.erstellt_am, {% endif %}case when k.lead_typ = 'A2' then 0 else 1 end, k.ki_einstufung, k.alter_stufe, k.ki_score desc, k.vorscore desc, k.firma_id) as int) as rang,
    k.gelegenheit_id,
    k.titel, k.text, k.url, k.ort, k.bundesland,
    k.lead_typ, k.ki_einstufung, k.ki_score, k.ki_anlass, k.ki_begruendung,
    k.groesse, k.mitarbeiter,
    {% if mit_auftraegen -%}
    case when k.auftrag_id is null then k.firma_name else coalesce(f.firma_name, k.firma_name, b.firma_name) end as firma_name,
    {%- else -%}
    k.firma_name,
    {%- endif %}
    f.geschaeftsfuehrung,
    {% if mit_angaben %}coalesce({% endif %}case when f.master_firma_bk like 'd:%' then concat('https://', substring(f.master_firma_bk, 3, 400))
         when f.master_firma_bk like 'fn:%' and f.domain is not null then concat('https://', f.domain) end{% if mit_angaben %}, w.wert){% endif %} as website,
    f.anzahl_gelegenheiten,
    {% if mit_auftraegen -%}
    cast(k.auftrag_id as varchar(20))                                           as auftrag_id,
    k.hinweis                                                                   as auftrag_hinweis,
    k.grund,
    b.bekannte_kontakte,
    cast(case when k.lead_typ = 'A2' then 'recruiter' else 'fach' end as varchar(9)) as such_art
from zeile k
left join {{ ref('lead_firmen') }} f on f.firma_id = k.firma_id
left join bekannt b on b.firma_id = k.firma_id
    {%- if mit_angaben %}
left join angabe_website w on w.firma_id = k.firma_id
    {%- endif %}
    {%- else -%}
    cast(null as varchar(20))                                                   as auftrag_id,
    cast(null as nvarchar(1000))                                                as auftrag_hinweis,
    cast('neu' as varchar(12))                                                  as grund,
    cast(null as nvarchar(4000))                                                as bekannte_kontakte,
    cast(case when k.lead_typ = 'A2' then 'recruiter' else 'fach' end as varchar(9)) as such_art
from kandidat k
left join {{ ref('lead_firmen') }} f on f.firma_id = k.firma_id
    {%- if mit_angaben %}
left join angabe_website w on w.firma_id = k.firma_id
    {%- endif %}
where k.rn = 1
    {%- endif %}
