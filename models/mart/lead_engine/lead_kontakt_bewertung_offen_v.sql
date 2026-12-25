{#
    Mart (publizierte View): lead_kontakt_bewertung_offen_v
    Grain: 1 Zeile je Ansprechperson (steuerung.kontakt) ohne Bewertung, Status 'vorgeschlagen', Firma nicht gesperrt (herkunft egal).
    Ohne Job-Kontakte, deren Profil bei der Firma auf der Merkliste steht (steuerung.kontakt_ausschluss, SHA2-256 der kleingeschriebenen Adresse).
    Lead-Kontext: die Gelegenheit, zu der gesucht wurde. Leer, wenn keine angegeben ist oder sie aus dem 30-Tage-Fenster gefallen ist.
    Schluessel: kontakt_id (varchar, erste Spalte; das MCP-Blaettern scheitert an grossen bigint-Schluesseln).
    Quellen: steuerung.kontakt, steuerung.kontakt_bewertung, steuerung.kontakt_ausschluss, steuerung.firma_status, lead_gelegenheiten, lead_firmen,
             landing.lead_engine_ki_bewertung (alles live bis auf die Mart-Tabellen)
    Version: 2026-12-25 V1.0 Erste Fassung
             2026-12-25 V1.1 firma_name mit Rueckfall auf den Kontakt, standort, beleg_stand, Merkliste
#}
{{ config(materialized='view', tags=['report']) }}

with ki as (   -- juengstes Urteil je Gelegenheit, live
    select x.gelegenheit_id, x.ki_anlass, x.ki_begruendung
    from (select k.*, row_number() over (partition by k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn
          from {{ source('lead_engine', 'lead_engine_ki_bewertung') }} k) x
    where x.rn = 1
)

select
    cast(k.kontakt_id as varchar(20))                                            as kontakt_id,
    k.name, k.rolle, k.linkedin_url, k.quelle_url, k.beleg, k.beleg_stand, k.standort,
    k.firma_id,
    coalesce(f.firma_name, g.firma_name, k.firma_name)                           as firma_name,
    k.gelegenheit_id,
    g.titel, g.text, g.ort,
    ki.ki_anlass, ki.ki_begruendung,
    coalesce(g.groesse, f.groesse)                                               as groesse,
    f.geschaeftsfuehrung
from {{ source('steuerung', 'kontakt') }} k
left join {{ ref('lead_gelegenheiten') }} g on g.gelegenheit_id = k.gelegenheit_id and g.firma_id = k.firma_id
left join {{ ref('lead_firmen') }} f on f.firma_id = k.firma_id
left join ki on ki.gelegenheit_id = g.gelegenheit_id
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = k.firma_id
where k.status = 'vorgeschlagen'{{ lead_engine_standard_profil('k', 'kontakt') }}
  and case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end = 0
  and not exists (select 1 from {{ source('steuerung', 'kontakt_bewertung') }} b where b.kontakt_id = k.kontakt_id)
  and not (k.herkunft = 'job' and exists (
      select 1 from {{ source('steuerung', 'kontakt_ausschluss') }} a
      where a.firma_id = k.firma_id{{ lead_engine_standard_profil('a', 'kontakt_ausschluss') }}
        and a.profil_hash = hashbytes('SHA2_256', cast(lower(k.linkedin_url) as nvarchar(500)))))
