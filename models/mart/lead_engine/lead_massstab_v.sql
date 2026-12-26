{#
    Mart (publizierte View): lead_massstab_v
    Gemeinsamer Massstab der KI-Bewertung (Skill lead-bewertung und Mittagsaufgabe lesen ihn zuerst): freigegebener Kurztext und
    Beispiele aus den Entscheidungen von Personen. Nur Standardprofil 'data-und-bi', wie die Alt-Views.
    Grain: 1 Zeile je Eintrag (art 'kurztext' hoechstens eine, art 'beispiel' hoechstens 20 = 1 Zeile je Gelegenheit).
    Schluessel massstab_id (varchar, erste Spalte): 'kurztext' bzw. 'b-<gelegenheit_id>'. rang: Kurztext 0, Beispiele ab 1.
    Beispiele: steuerung.gelegenheit_status. interessant, beworben, kontaktiert = passt; kein_fit = passt_nicht, ausser mit grund_art
      'vergeben' oder 'keine_zeit' (sagen nichts ueber die Passung). Alles andere zaehlt nicht. Nur Entscheidungen, keine KI-Urteile.
    Auswahl: je Entscheidung hoechstens 10, zuerst Widersprueche, dann juengste; fehlt eine Seite, fuellt die andere bis 20 auf.
      Kein Zeitfenster: Titel und Text kommen aus bv_gelegenheit_score, nicht aus lead_gelegenheiten. Dort fehlen Leads nach 30 Tagen
      und Leads gesperrter Firmen; genau diese Entscheidungen sollen aber erhalten bleiben.
    entschieden_am (UTC): Beginn der ununterbrochenen Entscheidung laut Historie (system-versionierte Tabelle, FOR SYSTEM_TIME ALL).
      geaendert_am der aktuellen Zeile aendert sich auch bei einer blossen Notiz und waere dafuer zu spaet; interessant -> beworben
      behaelt den Zeitpunkt. Aus dem Sheet uebernommene Status tragen den Zeitpunkt der Uebernahme.
    ki_einstufung: juengstes Urteil mit bewertet_am <= entschieden_am (beide UTC: geaendert_am als Periodenbeginn von SQL Server,
      bewertet_am per sysutcdatetime() bzw. vom MCP-Aufrufer in UTC). Ohne frueheres Urteil NULL und kein Widerspruch.
    gelegenheit_id: Urteile und Entscheidungen alter IDs zaehlen zur heutigen (lead_gelegenheit_kennung, Macro lead_engine_ki_urteile).
    ist_widerspruch: passt und KI X, oder passt_nicht und KI A oder B.
    grund (nur passt_nicht): Text zu grund_art; ohne grund_art und bei 'anderes' der Freitext. grund_art gibt es ab Board-Migration 011.
    kurztext: nur mit Tabelle steuerung.profil_kurztext (Board-Migration 012). Nach jeder der Migrationen ist ein dbt-Lauf noetig.
    stand (varchar(20), in jeder Zeile gleich): juengste Aenderung (geaendert_am, auch Notiz) ueber alle Statuszeilen
      des Profils, auch nicht ausgewaehlte, und den Kurztext als yyyymmddThhmmss.mmm. Geaenderte Anzeigentexte aendern ihn nicht.
      Keine Zeile = Grundmassstab.
    Nie ausgegeben: notiz, Ansprechpersonen, geaendert_von.
    Quellen: bv_gelegenheit_score, lead_gelegenheit_kennung, landing.lead_engine_ki_bewertung, steuerung.gelegenheit_status, steuerung.profil_kurztext (live)
    Version: 2026-12-26 V1.1 vom Board-Nachzug geleerte Statuszeilen zaehlen nicht (Macro lead_engine_ohne_nachzug_rest)
    Version: 2026-12-25 V1.0 Erste Fassung
#}
{{ config(materialized='view', tags=['report']) }}

{%- set mit_grund_art = lead_engine_hat_spalte('gelegenheit_status', 'grund_art') %}
{%- set mit_kurztext = lead_engine_hat_spalte('profil_kurztext', 'kurztext') %}

{#- Seite der Entscheidung aus Status (und Grund); gleich fuer die aktuelle Zeile und die Historie -#}
{%- set seite -%}
case when s.status in ('interessant', 'beworben', 'kontaktiert') then 'passt'
                when s.status = 'kein_fit'{% if mit_grund_art %} and coalesce(s.grund_art, '') not in ('vergeben', 'keine_zeit'){% endif %} then 'passt_nicht'
                else 'keine' end
{%- endset %}

with aktuell as (   -- je Gelegenheit die juengste Zeile, falls alte und heutige ID einen Status haben
    select x.gelegenheit_id, x.entscheidung, x.grund, x.grund_art, x.geaendert_am
    from (select coalesce(kz.gelegenheit_id, s.gelegenheit_id) as gelegenheit_id,
           {{ seite }} as entscheidung,
           s.grund, {% if mit_grund_art %}s.grund_art{% else %}cast(null as varchar(30)) as grund_art{% endif %}, s.geaendert_am,
           row_number() over (partition by coalesce(kz.gelegenheit_id, s.gelegenheit_id) order by s.geaendert_am desc, s.gelegenheit_id) as rn
          from {{ source('steuerung', 'gelegenheit_status') }} s
          left join {{ ref('lead_gelegenheit_kennung') }} kz on kz.alt_gelegenheit_id = s.gelegenheit_id
          where 1 = 1{{ lead_engine_standard_profil('s', 'gelegenheit_status') }}{{ lead_engine_ohne_nachzug_rest('s') }}) x
    where x.rn = 1
),

verlauf as (   -- alle Fassungen der Status-Zeilen (Historie und aktuell)
    select coalesce(kz.gelegenheit_id, s.gelegenheit_id) as gelegenheit_id,
           {{ seite }} as entscheidung,
           s.geaendert_am
    from {{ source('steuerung', 'gelegenheit_status') }} for system_time all as s
    left join {{ ref('lead_gelegenheit_kennung') }} kz on kz.alt_gelegenheit_id = s.gelegenheit_id
    where 1 = 1{{ lead_engine_standard_profil('s', 'gelegenheit_status') }}{{ lead_engine_ohne_nachzug_rest('s') }}
),

seit as (   -- erste Fassung der laufenden Entscheidung: nach ihr gab es keine mit anderer Seite
    select a.gelegenheit_id, min(v.geaendert_am) as entschieden_am
    from aktuell a
    join verlauf v on v.gelegenheit_id = a.gelegenheit_id and v.entscheidung = a.entscheidung
    where a.entscheidung <> 'keine'
      and not exists (select 1 from verlauf x
                      where x.gelegenheit_id = a.gelegenheit_id and x.entscheidung <> a.entscheidung and x.geaendert_am > v.geaendert_am)
    group by a.gelegenheit_id
),

beurteilt as (
    select a.gelegenheit_id, g.titel, g.text, g.lead_typ,
           a.entscheidung, a.grund, a.grund_art, a.geaendert_am,
           s.entschieden_am,
           ki.ki_einstufung,
           cast(case when (a.entscheidung = 'passt' and ki.ki_einstufung = 'X')
                       or (a.entscheidung = 'passt_nicht' and ki.ki_einstufung in ('A', 'B')) then 1 else 0 end as int) as ist_widerspruch
    from aktuell a
    join seit s on s.gelegenheit_id = a.gelegenheit_id
    join {{ ref('bv_gelegenheit_score') }} g on g.cluster_key = a.gelegenheit_id
    outer apply (select top (1) k.ki_einstufung
                 from {{ lead_engine_ki_urteile() }} k
                 where k.gelegenheit_id = a.gelegenheit_id and k.bewertet_am <= s.entschieden_am
                 order by k.bewertet_am desc, k.bewertung_id desc) ki
),

je_seite as (
    select b.*,
           row_number() over (partition by b.entscheidung
                              order by b.ist_widerspruch desc, b.entschieden_am desc, b.gelegenheit_id) as nr_seite
    from beurteilt b
),

auswahl as (   -- zuerst bis zu 10 je Seite, freie Plaetze fuellt die andere Seite auf
    select top (20) j.*
    from je_seite j
    order by case when j.nr_seite <= 10 then 0 else 1 end, j.ist_widerspruch desc, j.entschieden_am desc, j.gelegenheit_id
),

eintraege as (
    select cast(concat('b-', a.gelegenheit_id) as varchar(50))                          as massstab_id,
           cast('beispiel' as varchar(10))                                              as art,
           cast(row_number() over (order by a.ist_widerspruch desc, a.entschieden_am desc, a.gelegenheit_id) as int) as rang,
           cast(a.titel as nvarchar(1000))                                              as titel,
           cast(left(a.text, 600) as nvarchar(4000))                                    as text,
           cast(a.lead_typ as varchar(2))                                               as lead_typ,
           cast(a.entscheidung as varchar(12))                                          as entscheidung,
           cast(case when a.entscheidung <> 'passt_nicht' then null
                     else case a.grund_art when 'technik' then N'Technik passt nicht'
                                           when 'aufgabe' then N'Aufgabe passt nicht'
                                           when 'ort' then N'Ort oder Anwesenheit'
                                           when 'vertragsart' then N'Festanstellung statt Auftrag'
                                           when 'firma' then N'Firma passt nicht'
                                           else a.grund end end as nvarchar(300))       as grund,
           cast(a.ki_einstufung as char(1))                                             as ki_einstufung,
           a.ist_widerspruch,
           cast(a.entschieden_am as datetime2(3))                                       as entschieden_am
    from auswahl a
{%- if mit_kurztext %}
    union all
    select cast('kurztext' as varchar(50)), cast('kurztext' as varchar(10)), 0,
           cast(null as nvarchar(1000)), cast(k.kurztext as nvarchar(4000)),
           cast(null as varchar(2)), cast(null as varchar(12)), cast(null as nvarchar(300)), cast(null as char(1)),
           0, cast(null as datetime2(3))
    from {{ source('steuerung', 'profil_kurztext') }} k
    where k.profil = 'data-und-bi'
{%- endif %}
),

letzte as (
    select max(x.geaendert_am) as geaendert_am
    from (select geaendert_am from aktuell
{%- if mit_kurztext %}
          union all
          select k.geaendert_am from {{ source('steuerung', 'profil_kurztext') }} k where k.profil = 'data-und-bi'
{%- endif %}) x
)

select
    e.massstab_id, e.art, e.rang, e.titel, e.text, e.lead_typ, e.entscheidung, e.grund, e.ki_einstufung, e.ist_widerspruch, e.entschieden_am,
    cast(replace(replace(convert(varchar(23), cast(l.geaendert_am as datetime2(3)), 126), '-', ''), ':', '') as varchar(20)) as stand
from eintraege e
cross join letzte l
