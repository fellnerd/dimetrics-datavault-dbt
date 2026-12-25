{#
    Mart (publizierte View): lead_kontakt_bewertung_offen_v
    Grain: 1 Zeile je Ansprechperson (steuerung.kontakt) ohne Bewertung, Status 'vorgeschlagen', Firma nicht gesperrt (herkunft egal).
    Ohne Job-Kontakte, deren Profil bei der Firma auf der Merkliste steht (steuerung.kontakt_ausschluss, SHA2-256 der kleingeschriebenen Adresse).
    Auftrag kontakt_pruefen aus dem Board (offen: erledigt_am leer, keine Bewertung seit erstellt_am): grund 'angefordert', auch fuer bewertete
      Kontakte, jeden Status und unabhaengig von der Merkliste; gesperrte Firmen nie. Sonst grund 'neu'.
      Ohne Spalte steuerung.ki_auftrag.erstellt_am (vor Board-Migration 009): keine Auftraege, grund 'neu'; nach der Migration ist ein dbt-Lauf noetig.
    Lead-Kontext: die Gelegenheit, zu der gesucht wurde. Leer, wenn keine angegeben ist oder sie aus dem 30-Tage-Fenster gefallen ist.
    Schluessel: kontakt_id (varchar, erste Spalte; das MCP-Blaettern scheitert an grossen bigint-Schluesseln).
    Quellen: steuerung.kontakt, steuerung.kontakt_bewertung, steuerung.kontakt_ausschluss, steuerung.firma_status, lead_gelegenheiten, lead_firmen,
             landing.lead_engine_ki_bewertung (alles live bis auf die Mart-Tabellen)
    Version: 2026-12-25 V1.2 Einzelpruefung aus dem Board: auftrag_id, auftrag_hinweis, grund
    Version: 2026-12-25 V1.0 Erste Fassung
             2026-12-25 V1.1 firma_name mit Rueckfall auf den Kontakt, standort, beleg_stand, Merkliste
    Version: 2026-12-25 V1.3 Urteile alter gelegenheit_id zaehlen mit (Macro lead_engine_ki_urteile)
#}
{{ config(materialized='view', tags=['report']) }}

{#- Board-Migration 009: Auftraege mit erstellt_am -#}
{%- set mit_auftraegen = lead_engine_hat_spalte('ki_auftrag', 'erstellt_am') %}

with ki as (   -- juengstes Urteil je Gelegenheit, live
    select x.gelegenheit_id, x.ki_anlass, x.ki_begruendung
    from (select k.*, row_number() over (partition by k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn
          from {{ lead_engine_ki_urteile() }} k) x
    where x.rn = 1
){% if mit_auftraegen %},

auftrag as (   -- offene Pruefauftraege aus dem Board, je Kontakt der aelteste
    select x.kontakt_id, x.auftrag_id, x.hinweis
    from (select a.kontakt_id, a.auftrag_id, a.kommentar as hinweis,
                 row_number() over (partition by a.kontakt_id order by a.erstellt_am, a.auftrag_id) as rn
          from {{ source('steuerung', 'ki_auftrag') }} a
          where a.art = 'kontakt_pruefen' and a.kontakt_id is not null and a.erledigt_am is null{{ lead_engine_standard_profil('a', 'ki_auftrag') }}
            and not exists (select 1 from {{ source('steuerung', 'kontakt_bewertung') }} b
                            where b.kontakt_id = a.kontakt_id and b.bewertet_am >= a.erstellt_am)) x
    where x.rn = 1
){% endif %}

select
    cast(k.kontakt_id as varchar(20))                                            as kontakt_id,
    k.name, k.rolle, k.linkedin_url, k.quelle_url, k.beleg, k.beleg_stand, k.standort,
    k.firma_id,
    coalesce(f.firma_name, g.firma_name, k.firma_name)                           as firma_name,
    k.gelegenheit_id,
    g.titel, g.text, g.ort,
    ki.ki_anlass, ki.ki_begruendung,
    coalesce(g.groesse, f.groesse)                                               as groesse,
    f.geschaeftsfuehrung,
    {% if mit_auftraegen -%}
    cast(au.auftrag_id as varchar(20))                                           as auftrag_id,
    au.hinweis                                                                   as auftrag_hinweis,
    cast(case when au.kontakt_id is not null then 'angefordert' else 'neu' end as varchar(12)) as grund
    {%- else -%}
    cast(null as varchar(20))                                                    as auftrag_id,
    cast(null as nvarchar(1000))                                                 as auftrag_hinweis,
    cast('neu' as varchar(12))                                                   as grund
    {%- endif %}
from {{ source('steuerung', 'kontakt') }} k
left join {{ ref('lead_gelegenheiten') }} g on g.gelegenheit_id = k.gelegenheit_id and g.firma_id = k.firma_id
left join {{ ref('lead_firmen') }} f on f.firma_id = k.firma_id
left join ki on ki.gelegenheit_id = g.gelegenheit_id
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = k.firma_id
{% if mit_auftraegen -%}
left join auftrag au on au.kontakt_id = k.kontakt_id
{% endif -%}
where case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0{{ lead_engine_standard_profil('k', 'kontakt') }}
  and ({% if mit_auftraegen %}au.kontakt_id is not null or ({% endif %}
          k.status = 'vorgeschlagen'
        and not exists (select 1 from {{ source('steuerung', 'kontakt_bewertung') }} b where b.kontakt_id = k.kontakt_id)
        and not (k.herkunft = 'job' and exists (
            select 1 from {{ source('steuerung', 'kontakt_ausschluss') }} a
            where a.firma_id = k.firma_id{{ lead_engine_standard_profil('a', 'kontakt_ausschluss') }}
              and a.profil_hash = hashbytes('SHA2_256', cast(lower(k.linkedin_url) as nvarchar(500)))))
      {% if mit_auftraegen %}){% endif %})
