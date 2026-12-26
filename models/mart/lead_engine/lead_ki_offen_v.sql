{#
    Mart (publizierte View): lead_ki_offen_v
    Arbeitsliste fuer den Skill lead-bewertung (taeglich 06:30): Gelegenheiten, die ein KI-Urteil brauchen.
    Aufnahme: wie lead_gelegenheiten_v (30 Tage, nicht ausgeschlossen) und vorscore >= 40 oder leitung_art = 'daten' (Leitung fuer Daten, auch ohne Text), Status nicht 'kein fit' oder 'erledigt', und
      grund 'neu'        : noch kein KI-Urteil
      grund 'geaendert'  : seit dem letzten Urteil haben sich Titel, Text, Ort, Vertrag, Budget oder Frist geaendert oder eine Quelle kam dazu.
                           Vorberechnet in lead_gelegenheiten.inhalt_geaendert_am.
      grund 'angefordert': im Board wurde "Neu bewerten" gewaehlt (auch unter Vorscore 40 und bei Dubletten), auch ohne bisheriges Urteil.
    Board (Schema steuerung, live): kein_fit, erledigt, beworben, kontaktiert, spaeter bis zur Wiedervorlage und gesperrte Firmen entfallen.
      Ein offener Auftrag gilt trotz Board-Status und Profil-Status; nur gesperrte Firmen bleiben draussen.
    Auftrag offen: erledigt_am leer und kein Urteil seit erstellt_am. auftrag_id, auftrag_hinweis: nur bei offenem Auftrag.
      Ohne Spalte steuerung.ki_auftrag.erstellt_am (vor Board-Migration 009) Verhalten wie bisher (geaendert_am), beide Spalten leer;
      nach der Migration ist ein dbt-Lauf noetig.
    datenstand_am: Ladezeit des Marts; ist sie nicht von heute, sind die Daten veraltet.
    Dubletten (gleicher Titel vom gleichen Auftraggeber, innerhalb von 30 Tagen veroeffentlicht) erscheinen nur einmal (die fruehere), siehe lead_gelegenheiten.ist_dublette.
    rang (kleiner = frueher): 1 im Board angefordert (auch bei grund 'neu') · 2 Auftrag A1/A2/A3, veroeffentlicht in den letzten 3 Tagen, oder
      in den letzten 3 Tagen gefunden und hoechstens 14 Tage alt · 3 uebrige Auftraege · 4 Rest. Tage nach Kalender (UTC).
    Sortierung der Ausgabe: rang aufsteigend, dann vorscore absteigend (ORDER BY im Abruf). Schluessel gelegenheit_id (varchar, erste Spalte).
    Duenne View auf lead_gelegenheiten und lead_firmen (Tageslauf). Live nur: Ausschluss bereits bewerteter Gelegenheiten ueber
    landing.lead_engine_ki_bewertung (juengstes Urteil je Gelegenheit).
    Quellen: lead_gelegenheiten, lead_firmen, landing.lead_engine_ki_bewertung, steuerung.* (live)
    Version: 2026-12-25 V1.5 neue Spalten gefunden_am und rang (am Ende)
    Version: 2026-12-25 V1.4 Einzelpruefung aus dem Board: offener Auftrag gilt trotz Status, auftrag_id, auftrag_hinweis
    Version: 2026-12-25 V1.3 Rueckkanal aus dem Board (Status, Sperre, Neu bewerten), datenstand_am
    Version: 2026-11-03 V1.0 Erste Fassung
    Version: 2026-11-04 V1.2 ohne Dubletten
    Version: 2026-11-04 V1.1 Duenne View auf den Tabellen (MCP-Laufzeit), inhalt_geaendert_am vorberechnet
    Version: 2026-12-25 V1.6 Urteile alter gelegenheit_id zaehlen mit (Macro lead_engine_ki_urteile)
    Version: 2026-12-26 V1.7 Leitungsstellen fuer Daten auch unter Vorscore 40
#}
{{ config(materialized='view', tags=['report']) }}

{#- Board-Migration 009: Auftraege mit erstellt_am -#}
{%- set mit_auftraegen = lead_engine_hat_spalte('ki_auftrag', 'erstellt_am') %}

with ki as (   -- juengstes Urteil je Gelegenheit, live
    select x.gelegenheit_id, x.ki_einstufung, x.bewertet_am
    from (select k.*, row_number() over (partition by k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn
          from {{ lead_engine_ki_urteile() }} k) x
    where x.rn = 1
),

{% if mit_auftraegen -%}
auftrag as (   -- im Board angeforderte Neubewertung (je Gelegenheit der juengste nicht erledigte Auftrag)
    select x.gelegenheit_id, x.auftrag_id, x.hinweis, x.angefordert_am
    from (select a.gelegenheit_id, a.auftrag_id, a.kommentar as hinweis, a.erstellt_am as angefordert_am,
                 row_number() over (partition by a.gelegenheit_id order by a.erstellt_am desc, a.auftrag_id desc) as rn
          from {{ source('steuerung', 'ki_auftrag') }} a
          where a.art = 'neu_bewerten' and a.erledigt_am is null{{ lead_engine_standard_profil('a', 'ki_auftrag') }}) x
    where x.rn = 1
)
{%- else -%}
auftrag as (   -- vor Board-Migration 009: angeforderte Neubewertung laut geaendert_am
    select a.gelegenheit_id, cast(null as bigint) as auftrag_id, cast(null as nvarchar(1000)) as hinweis, max(a.geaendert_am) as angefordert_am
    from {{ source('steuerung', 'ki_auftrag') }} a
    where a.art = 'neu_bewerten' and a.erledigt_am is null{{ lead_engine_standard_profil('a', 'ki_auftrag') }}
    group by a.gelegenheit_id
)
{%- endif %}

select
    g.gelegenheit_id,
    g.vorscore, g.lead_typ,
    g.titel, g.url,
    g.text,
    g.firma_name,
    g.firma_id,
    g.ort, g.ort_quelle, g.bundesland, g.ist_remote, g.veroeffentlicht_am,
    g.begruendung_kurz,
    g.p_thema, g.p_typ, g.p_region, g.p_frische, g.p_passung, g.p_bonus, g.p_abzug,
    g.groesse,
    g.ist_konzern,
    f.groessenklasse, f.groessenklasse_code, f.abschluss_stichtag,
    f.bilanzsumme, f.umsatzerloese, f.eigenkapital, f.jahresergebnis, f.mitarbeiter_abschluss,
    f.fn, f.rechtsform, f.firmenbuch_sitz, f.firmenbuch_ereignisse,
    f.geschaeftsfuehrung, coalesce(f.anzahl_prokuristen, 0) as anzahl_prokuristen,
    case {% if mit_auftraegen %}when a.gelegenheit_id is not null then 'angefordert'
         {% endif %}when ki.gelegenheit_id is null then 'neu'
         {% if not mit_auftraegen %}when a.angefordert_am > ki.bewertet_am then 'angefordert'
         {% endif %}else 'geaendert' end                                                      as grund,
    ki.ki_einstufung                                                               as ki_bisherige_einstufung,
    ki.bewertet_am                                                                 as ki_bewertet_am,
    g.dss_load_date                                                                as datenstand_am,
    cast(a.auftrag_id as varchar(20))                                              as auftrag_id,
    a.hinweis                                                                      as auftrag_hinweis,
    g.gefunden_am,
    cast(case when a.angefordert_am is not null and (ki.gelegenheit_id is null or a.angefordert_am > ki.bewertet_am) then 1
              when g.lead_typ in ('A1', 'A2', 'A3')
                   and (g.veroeffentlicht_am >= dateadd(day, -3, cast(getdate() as date))
                        or (g.gefunden_am >= cast(dateadd(day, -3, cast(getdate() as date)) as datetime2(6))
                            and g.veroeffentlicht_am >= dateadd(day, -14, cast(getdate() as date)))) then 2
              when g.lead_typ in ('A1', 'A2', 'A3') then 3
              else 4 end as int)                                                   as rang
from {{ ref('lead_gelegenheiten') }} g
left join ki on ki.gelegenheit_id = g.gelegenheit_id
left join {{ ref('lead_firmen') }} f on f.firma_id = g.firma_id
left join auftrag a on a.gelegenheit_id = g.gelegenheit_id{% if mit_auftraegen %}   -- nur offene: noch kein Urteil seit dem Auftrag
                   and (ki.gelegenheit_id is null or a.angefordert_am > ki.bewertet_am){% endif %}
left join {{ source('steuerung', 'gelegenheit_status') }} gs on gs.gelegenheit_id = g.gelegenheit_id{{ lead_engine_standard_profil('gs', 'gelegenheit_status') }}
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = g.firma_id
{% if mit_auftraegen -%}
where (   a.gelegenheit_id is not null   -- offener Auftrag: unabhaengig von Vorscore, Dublette und Status
       or (    (g.vorscore >= 40 or g.leitung_art = 'daten') and g.ist_dublette = 0 and (ki.gelegenheit_id is null or g.inhalt_geaendert_am > ki.bewertet_am)
           and coalesce(g.status, '') not in ('kein fit', 'erledigt')
           -- Entscheidungen aus dem Board, live
           and coalesce(gs.status, 'neu') not in ('kein_fit', 'erledigt', 'beworben', 'kontaktiert')
           -- CASE statt NOT (...): ohne Eintrag im Board ist der Status NULL, NOT (NULL) wuerde jede Zeile verwerfen
           and case when gs.status = 'spaeter' and gs.wiedervorlage > cast(getdate() as date) then 1 else 0 end = 0))
{%- else -%}
where (   ((g.vorscore >= 40 or g.leitung_art = 'daten') and g.ist_dublette = 0 and (ki.gelegenheit_id is null or g.inhalt_geaendert_am > ki.bewertet_am))
       or (a.angefordert_am is not null and (ki.gelegenheit_id is null or a.angefordert_am > ki.bewertet_am)))
  and coalesce(g.status, '') not in ('kein fit', 'erledigt')
  -- Entscheidungen aus dem Board, live
  and coalesce(gs.status, 'neu') not in ('kein_fit', 'erledigt', 'beworben', 'kontaktiert')
  -- CASE statt NOT (...): ohne Eintrag im Board ist der Status NULL, NOT (NULL) wuerde jede Zeile verwerfen
  and case when gs.status = 'spaeter' and gs.wiedervorlage > cast(getdate() as date) then 1 else 0 end = 0
{%- endif %}
  and case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0
