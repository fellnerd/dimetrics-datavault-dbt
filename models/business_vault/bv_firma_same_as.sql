{#
    Business Vault (virtuell): bv_firma_same_as
    Zweck: jeder Firma (hub_firma, je Quelle getrennt) einen Master zuordnen, damit dieselbe Firma aus karriere, TheirStack,
           website, Firmenprofil, Adzuna, freelancermap und Vergabedaten, Hays, StepStone und derStandard
           zusammenfindet.
    Reihenfolge der Regeln: FN (Impressum, Firmenbuch, Vergabedaten) -> Domain ohne www. -> normalisierter Name
           (klein, Rechtsformen und Sonderzeichen entfernt). Hat eine Firma nur einen Namen, ein anderer Eintrag mit demselben
           Namen aber eine Domain, uebernimmt sie diese Domain (abgleich_regel 'name>domain').
    Grain: 1 Zeile je hk_firma (ohne firma_bk '-1').
    Hat eine Firma keine FN, aber dieselbe Domain wie eine Firma mit FN, uebernimmt sie deren FN ('domain>fn').
    Ausgabe: master_firma_bk ('fn:<fn>' | 'd:<domain>' | 'n:<name>' | '<quelle>:<bk>'), abgleich_regel (fn, domain>fn, domain, name>domain, name, name>bestand, keine).
    StepStone und derStandard liefern nur Namen: gibt es denselben Namen (ohne ' filiale ...'/' zentrale ...') schon in einer bisherigen Quelle, uebernehmen sie
    deren Master ('name>bestand'). Die Master der bisherigen Quellen aendern sich dadurch nicht.
    Quellen: hub_firma, sat_firma__karriere, __theirstack, __firmenprofil, __adzuna, __website, __freelancermap, __vergabe, __hays, __stepstone,
             __derstandard (jeweils aktueller Stand)
    Version: 2026-10-26 V1.0 Initialversion (ohne FN)
    Version: 2026-11-02 V1.1 FN aus sat_firma__impressum
    Version: 2026-11-02 V1.2 FN auch aus sat_firma__firmenbuch, einheitlich normalisiert (Macro lead_engine_fn_norm)
    Version: 2026-12-25 V1.3 freelancermap (nur Name) und Vergabedaten (Auftragnehmer mit FN oder Name). Bestehende Master bleiben gleich: beide Quellen liefern keine Domain
    Version: 2026-12-25 V1.4 hays, stepstone, derstandard; name>bestand fuer die beiden Stellenportale
#}
{{ config(materialized='view', tags=['business_vault']) }}

with f as (
    select
        h.hk_firma, h.collision_code, h.firma_bk,
        coalesce(k.company_name, t.company_name, fp.firma_name, ad.firma_name, wf.firma_name, ffm.firma_name, fvg.firma_name,
                 fhy.firma_name, fss.firma_name, fds.firma_name) as firma_name,
        coalesce({{ lead_engine_domain('t.company_domain') }},
                 {{ lead_engine_domain('fp.website_url') }},
                 case when h.collision_code = 'website' and h.firma_bk <> '-1' then lower(h.firma_bk) end) as domain,
        coalesce({{ lead_engine_fn_norm('imp.fn') }}, fb.fn, fvg.firmenbuchnummer) as fn
    from {{ ref('hub_firma') }} h
    left join {{ ref('sat_firma__karriere') }} k   on k.hk_firma = h.hk_firma  and k.dss_is_current = 'Y'
    left join {{ ref('sat_firma__theirstack') }} t on t.hk_firma = h.hk_firma  and t.dss_is_current = 'Y'
    left join {{ ref('sat_firma__firmenprofil') }} fp on fp.hk_firma = h.hk_firma and fp.dss_is_current = 'Y'
    left join {{ ref('sat_firma__adzuna') }} ad    on ad.hk_firma = h.hk_firma and ad.dss_is_current = 'Y'
    left join {{ ref('sat_firma__website') }} wf   on wf.hk_firma = h.hk_firma and wf.dss_is_current = 'Y'
    left join {{ ref('sat_firma__impressum') }} imp on imp.hk_firma = h.hk_firma and imp.dss_is_current = 'Y'
    left join {{ ref('sat_firma__firmenbuch') }} fb on fb.hk_firma = h.hk_firma and fb.dss_is_current = 'Y'
    left join {{ ref('sat_firma__freelancermap') }} ffm on ffm.hk_firma = h.hk_firma and ffm.dss_is_current = 'Y'
    left join {{ ref('sat_firma__vergabe') }} fvg on fvg.hk_firma = h.hk_firma and fvg.dss_is_current = 'Y'
    left join {{ ref('sat_firma__hays') }} fhy on fhy.hk_firma = h.hk_firma and fhy.dss_is_current = 'Y'
    left join {{ ref('sat_firma__stepstone') }} fss on fss.hk_firma = h.hk_firma and fss.dss_is_current = 'Y'
    left join {{ ref('sat_firma__derstandard') }} fds on fds.hk_firma = h.hk_firma and fds.dss_is_current = 'Y'
    where h.firma_bk <> '-1'
),

n as (
    select f.*,
           case when f.collision_code in ('stepstone', 'derstandard') then {{ lead_engine_portal_firma('f.firma_name') }}
                else {{ lead_engine_name_norm('f.firma_name') }} end as name_norm,
           case when f.collision_code in ('stepstone', 'derstandard') then 1 else 0 end as ist_portal
    from f
),

domain_fn as (
    select domain, min(fn) as fn
    from n
    where domain is not null and fn is not null
    group by domain
),

name_domain as (
    select name_norm, min(domain) as domain
    from n
    where domain is not null and name_norm <> ''
    group by name_norm
)

m as (
    select
        n.hk_firma, n.collision_code, n.firma_bk, n.firma_name, n.domain, n.name_norm, n.ist_portal, coalesce(n.fn, df.fn) as fn,
        case when coalesce(n.fn, df.fn) is not null then 'fn:' + coalesce(n.fn, df.fn)
             when coalesce(n.domain, nd.domain) is not null then 'd:' + coalesce(n.domain, nd.domain)
             when n.name_norm <> '' then 'n:' + n.name_norm
             else n.collision_code + ':' + n.firma_bk end as master_firma_bk,
        case when n.fn is not null then 'fn'
             when df.fn is not null then 'domain>fn'
             when n.domain is not null then 'domain'
             when nd.domain is not null then 'name>domain'
             when n.name_norm <> '' then 'name'
             else 'keine' end as abgleich_regel
    from n
    left join name_domain nd on nd.name_norm = n.name_norm
    left join domain_fn df on df.domain = n.domain
),

bestand as (   -- Master der bisherigen Quellen je Name (Fensterfunktion statt Selbst-Join: die View ist teuer). FN vor Domain vor Name, dann Quelle
    select m.*,
           first_value(case when m.ist_portal = 0 then m.master_firma_bk end) over (
               partition by case when m.name_norm <> '' then m.name_norm else convert(nvarchar(4000), m.hk_firma, 2) end
               order by m.ist_portal,
                        case when m.master_firma_bk like 'fn:%' then 0 when m.master_firma_bk like 'd:%' then 1 else 2 end,
                        case m.collision_code when 'karriere' then 1 when 'theirstack' then 2 when 'website' then 3 when 'adzuna' then 4 else 5 end,
                        m.master_firma_bk, m.hk_firma) as master_bestand
    from m
)

select
    hk_firma, collision_code, firma_bk, firma_name, domain, name_norm, fn,
    case when ist_portal = 1 and master_bestand is not null then master_bestand else master_firma_bk end as master_firma_bk,
    case when ist_portal = 1 and master_bestand is not null then 'name>bestand' else abgleich_regel end as abgleich_regel
from bestand
