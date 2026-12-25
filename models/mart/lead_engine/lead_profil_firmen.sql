{#
    Mart (Tabelle, Tageslauf): lead_profil_firmen
    Grain: 1 Zeile je (profil, Master-Firma) mit mindestens einer Gelegenheit in lead_profil_gelegenheiten. Gegenstueck zu lead_firmen.
    Firmenbuch- und Abschlussdaten aus lead_firmen, wenn die Firma dort vorkommt (Standardprofil), sonst NULL. themen ist 'Suche'.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['report'],
          post_hook=["alter table {{ this }} alter column [profil] varchar(40) not null",
                     "alter table {{ this }} alter column [firma_id] varchar(32) not null",
                     "alter table {{ this }} add primary key clustered ([profil], [firma_id])",
                     "create nonclustered index [ix_{{ this.name }}_vorscore] on {{ this }} ([profil], [bester_vorscore] desc)"]) }}

with g as (
    select x.*,
           row_number() over (partition by x.profil, x.master_firma_bk order by x.vorscore desc, x.veroeffentlicht_am desc, x.gelegenheit_id) as rn
    from {{ ref('lead_profil_gelegenheiten') }} x
    where x.master_firma_bk is not null
),

je_firma as (
    select profil, master_firma_bk,
           count(*)                                        as anzahl_gelegenheiten,
           sum(case when vorscore >= 40 then 1 else 0 end) as anzahl_ab_40,
           max(vorscore)                                   as bester_vorscore,
           max(ist_konzern)                                as ist_konzern,
           max(ist_vermittler)                             as ist_vermittler,
           min(erste_sichtung)                             as erste_sichtung,
           max(letzte_sichtung)                            as letzte_sichtung
    from g
    group by profil, master_firma_bk
),

quellen as (
    select x.profil, x.master_firma_bk, string_agg(x.q, ', ') within group (order by x.q) as quellen
    from (select distinct g.profil, g.master_firma_bk, ltrim(rtrim(sp.[value])) as q
          from g cross apply string_split(g.quellen, ',') sp) x
    group by x.profil, x.master_firma_bk
),

regionen as (
    select x.profil, x.master_firma_bk, string_agg(x.bundesland, ', ') within group (order by x.bundesland) as regionen
    from (select distinct profil, master_firma_bk, bundesland from g where bundesland is not null) x
    group by x.profil, x.master_firma_bk
),

titel as (
    select profil, master_firma_bk,
           left(string_agg(cast(concat(titel, ' [', lead_typ, ' ', vorscore, ']') as nvarchar(max)), ' | ')
                within group (order by vorscore desc), 2000) as gelegenheiten
    from g
    where rn <= 5
    group by profil, master_firma_bk
)

select
    b.profil,
    b.firma_id,
    b.master_firma_bk,
    b.firma_name,
    jf.bester_vorscore, b.lead_typ                                  as bester_lead_typ,
    jf.anzahl_gelegenheiten, jf.anzahl_ab_40,
    cast('Suche' as nvarchar(4000))                                 as themen,
    rg.regionen, b.bundesland                                       as region_beste,
    b.groesse, b.mitarbeiter, jf.ist_konzern, jf.ist_vermittler,
    b.branche, b.technologien,
    lf.fn, lf.rechtsform, lf.firmenbuch_sitz,
    lf.geschaeftsfuehrung, coalesce(lf.anzahl_prokuristen, 0)       as anzahl_prokuristen,
    lf.groessenklasse, lf.abschluss_stichtag,
    lf.bilanzsumme, lf.umsatzerloese, lf.eigenkapital, lf.jahresergebnis,
    lf.mitarbeiter_abschluss,
    q.quellen,
    jf.erste_sichtung, jf.letzte_sichtung,
    t.gelegenheiten                                                 as beste_gelegenheiten,
    lf.firmenbuch_ereignisse,
    cast(getdate() as datetime2(6))                                 as dss_load_date,
    cast('lead_profil_gelegenheiten' as varchar(50))                as dss_record_source
from g b
join je_firma jf on jf.profil = b.profil and jf.master_firma_bk = b.master_firma_bk
left join quellen q on q.profil = b.profil and q.master_firma_bk = b.master_firma_bk
left join regionen rg on rg.profil = b.profil and rg.master_firma_bk = b.master_firma_bk
left join titel t on t.profil = b.profil and t.master_firma_bk = b.master_firma_bk
left join {{ ref('lead_firmen') }} lf on lf.firma_id = b.firma_id
where b.rn = 1
