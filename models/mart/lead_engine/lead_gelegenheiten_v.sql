{#
    Mart (publizierte View): lead_gelegenheiten_v
    Grain: 1 Zeile je Gelegenheit (Cluster derselben Stelle aus mehreren Quellen; Repraesentant mit dem besten Text), veroeffentlicht oder
           zuletzt gesehen in den letzten 30 Tagen, ohne ausgeschlossene (Festanstellung ueber Vermittler). Zweck: Tagesliste der besten
           Gelegenheiten per MCP/Skill lesen.
    Duenne View: Tabelle lead_gelegenheiten (Tageslauf) + juengstes KI-Urteil live aus landing.lead_engine_ki_bewertung (Urteile von 06:30 sofort sichtbar).
    Schluessel: gelegenheit_id (erste Spalte, Schluessel zum Blaettern) und gelegenheit_key als varchar (das MCP-Blaettern scheitert an grossen bigint-Schluesseln);
                firma_id (varchar, Hash des Masters) als Schluessel zu lead_firmen_v und lead_ki_offen_v, NULL ohne Master-Zuordnung.
    Bewertung: lead_typ, vorscore und alle Bausteine (p_*), begruendung_kurz, themen. Punkte aus ref_lead_engine__gewicht
               (Seed-Startwerte, ueberschrieben durch die Gewichte aus der Landing-Quelle suchprofil).
    Status: live aus dem Board (steuerung.gelegenheit_status), sonst Lead-Status aus dem Suchprofil. Im Board bearbeitete Gelegenheiten bleiben sichtbar
            (Status-Spalte), ebenso Firmen, die dort gesperrt sind (ist_firma_gesperrt = 1). Nur Status aus dem Suchprofil und dessen
            Sperrliste schliessen die Gelegenheit aus (bleibt mit Grund in bv_gelegenheit_score).
    KI-Urteil: ki_* (juengstes Urteil je gelegenheit_id); ki_erstbewertet_am = fruehestes Urteil, ebenfalls live.
    gefunden_am: Abrufzeitpunkt (UTC) der ersten Sichtung, aus der Tabelle.
    Quellen: lead_gelegenheiten, landing.lead_engine_ki_bewertung
    Version: 2026-10-26 V1.0 Erste Fassung
    Version: 2026-11-04 V1.1 Duenne View auf der Tabelle lead_gelegenheiten (MCP-Laufzeit)
    Version: 2026-12-20 V1.2 firma_id ergaenzt (Schluessel zu lead_firmen_v fuer das Lead Engine Board)
    Version: 2026-12-25 V1.3 Status live aus dem Board, neue Spalte ist_firma_gesperrt
    Version: 2026-12-25 V1.4 neue Spalten gefunden_am und ki_erstbewertet_am (am Ende)
    Version: 2026-12-25 V1.5 Urteile alter gelegenheit_id zaehlen mit (Macro lead_engine_ki_urteile)
    Version: 2026-12-26 V1.6 neue Spalte leitung_art (am Ende)
#}
{{ config(materialized='view', tags=['report']) }}

with ki as (   -- juengstes KI-Urteil je Gelegenheit, live aus der Eingangstabelle (Index gelegenheit_id, bewertet_am desc)
    select x.*
    from (select k.*, row_number() over (partition by k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn,
                 min(k.bewertet_am) over (partition by k.gelegenheit_id) as erstbewertet_am
          from {{ lead_engine_ki_urteile() }} k) x
    where x.rn = 1
)

select
    t.gelegenheit_id, t.gelegenheit_key,
    t.lead_typ, t.vorscore,
    t.p_thema, t.p_typ, t.p_region, t.p_frische, t.p_passung, t.p_bonus, t.p_abzug,
    t.begruendung_kurz, t.themen,
    t.titel, t.text, t.url,
    t.quellen,
    t.firma_name, t.firma_id, t.ist_konzern,
    t.groesse, t.mitarbeiter, t.technologien,
    t.ort, t.ort_quelle, t.plz, t.bundesland, t.ist_remote, t.ist_hybrid,
    t.vertragsart, t.veroeffentlicht_am, t.datum_geschaetzt, t.tage_online, t.reaktionen,
    t.budget,
    case when gs.status is null or gs.status = 'neu' then t.status
         when gs.status = 'kein_fit' then 'kein fit' when gs.status = 'spaeter' then 'später' else gs.status end as status,
    case when gs.status is null or gs.status = 'neu' then t.status_am else cast(gs.geaendert_am as date) end   as status_am,
    ki.ki_einstufung, ki.ki_score, ki.ki_begruendung, ki.ki_anlass, ki.ki_naechster_schritt, ki.ki_baustein,
    ki.bewertet_am                                                               as ki_bewertet_am,
    cast(case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end as int) as ist_firma_gesperrt,
    t.gefunden_am,
    ki.erstbewertet_am                                                           as ki_erstbewertet_am,
    t.leitung_art
from {{ ref('lead_gelegenheiten') }} t
left join ki on ki.gelegenheit_id = t.gelegenheit_id
left join {{ source('steuerung', 'gelegenheit_status') }} gs on gs.gelegenheit_id = t.gelegenheit_id{{ lead_engine_standard_profil('gs', 'gelegenheit_status') }}
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = t.firma_id
