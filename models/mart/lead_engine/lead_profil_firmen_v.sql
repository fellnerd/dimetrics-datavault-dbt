{#
    Mart (publizierte View): lead_profil_firmen_v
    Grain: 1 Zeile je (profil, Master-Firma). Spalte profil, danach exakt die Spalten von lead_firmen_v. KI-Kennzahlen live aus
    landing.lead_engine_profil_bewertung; status/status_am sind hier immer NULL (Firmenstatus kommt aus dem Board).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='view', tags=['report']) }}

with ki_firma as (
    select g.profil, g.firma_id, min(k.ki_einstufung) as ki_einstufung_beste, sum(case when k.ki_einstufung = 'A' then 1 else 0 end) as ki_anzahl_a
    from (select x.profil, x.gelegenheit_id, x.ki_einstufung
          from (select k0.*, row_number() over (partition by k0.profil, k0.gelegenheit_id order by k0.bewertet_am desc, k0.bewertung_id desc) as rn
                from {{ source('lead_engine', 'lead_engine_profil_bewertung') }} k0) x
          where x.rn = 1) k
    join {{ ref('lead_profil_gelegenheiten') }} g on g.profil = k.profil and g.gelegenheit_id = k.gelegenheit_id
    where g.firma_id is not null
    group by g.profil, g.firma_id
)

select
    f.profil,
    f.firma_id, f.master_firma_bk, f.firma_name,
    f.bester_vorscore, f.bester_lead_typ,
    f.anzahl_gelegenheiten, f.anzahl_ab_40,
    f.themen,
    f.regionen, f.region_beste,
    f.groesse, f.mitarbeiter, f.ist_konzern, f.ist_vermittler,
    f.branche, f.technologien,
    f.fn, f.rechtsform, f.firmenbuch_sitz,
    f.geschaeftsfuehrung, f.anzahl_prokuristen,
    f.groessenklasse, f.abschluss_stichtag,
    f.bilanzsumme, f.umsatzerloese, f.eigenkapital, f.jahresergebnis,
    f.mitarbeiter_abschluss,
    f.quellen,
    f.erste_sichtung, f.letzte_sichtung,
    f.beste_gelegenheiten,
    f.firmenbuch_ereignisse,
    kf.ki_einstufung_beste, coalesce(kf.ki_anzahl_a, 0)             as ki_anzahl_a,
    cast(null as nvarchar(50))                                      as status,
    cast(null as date)                                              as status_am
from {{ ref('lead_profil_firmen') }} f
left join ki_firma kf on kf.profil = f.profil and kf.firma_id = f.firma_id
