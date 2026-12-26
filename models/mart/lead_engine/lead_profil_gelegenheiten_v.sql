{#
    Mart (publizierte View): lead_profil_gelegenheiten_v
    Grain: 1 Zeile je (profil, gelegenheit_id). Spalte profil, danach exakt die Spalten von lead_gelegenheiten_v (gleiche Reihenfolge und Typen).
    Duenne View: Tabelle lead_profil_gelegenheiten + live das juengste Urteil aus landing.lead_engine_profil_bewertung, der Status je Profil
    (steuerung.gelegenheit_status) und die Firmensperre (steuerung.firma_status, gilt fuer alle Profile).
    Version: 2026-12-25 V1.0 Initialversion
    Version: 2026-12-25 V1.1 gefunden_am und ki_erstbewertet_am (je Profil), wie lead_gelegenheiten_v
    Version: 2026-12-26 V1.2 leitung_art, immer NULL (Signale gibt es nur beim Standardprofil; Spalten wie lead_gelegenheiten_v)
#}
{{ config(materialized='view', tags=['report']) }}

with ki as (
    select x.*
    from (select k.*, row_number() over (partition by k.profil, k.gelegenheit_id order by k.bewertet_am desc, k.bewertung_id desc) as rn,
                 min(k.bewertet_am) over (partition by k.profil, k.gelegenheit_id) as erstbewertet_am
          from {{ source('lead_engine', 'lead_engine_profil_bewertung') }} k) x
    where x.rn = 1
)

select
    t.profil,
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
    cast(case when gs.status is null or gs.status = 'neu' then null
              when gs.status = 'kein_fit' then 'kein fit' when gs.status = 'spaeter' then 'später' else gs.status end as nvarchar(50)) as status,
    case when gs.status is null or gs.status = 'neu' then null else cast(gs.geaendert_am as date) end as status_am,
    ki.ki_einstufung, ki.ki_score, ki.ki_begruendung, ki.ki_anlass, ki.ki_naechster_schritt, ki.ki_baustein,
    ki.bewertet_am                                                               as ki_bewertet_am,
    cast(case when fs.status = 'gesperrt' and (fs.gesperrt_bis is null or fs.gesperrt_bis >= cast(getdate() as date)) then 1 else 0 end as int) as ist_firma_gesperrt,
    t.gefunden_am,
    ki.erstbewertet_am                                                           as ki_erstbewertet_am,
    cast(null as varchar(5))                                                     as leitung_art
from {{ ref('lead_profil_gelegenheiten') }} t
left join ki on ki.profil = t.profil and ki.gelegenheit_id = t.gelegenheit_id
left join {{ lead_engine_profil_tabelle('gelegenheit_status', "cast(null as varchar(40)) as profil, cast(null as varchar(200)) as gelegenheit_id, cast(null as varchar(20)) as status, cast(null as datetime2(3)) as geaendert_am") }} gs
       on gs.profil = t.profil and gs.gelegenheit_id = t.gelegenheit_id
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = t.firma_id
