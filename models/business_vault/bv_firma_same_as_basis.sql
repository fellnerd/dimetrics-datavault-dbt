{#
    Business Vault: bv_firma_same_as_basis
    Hilfstabelle fuer bv_firma_same_as: Name, normalisierter Name, Domain und FN je Firma (aktueller Stand der Firmen-Satelliten), einmal berechnet.
    Eigene Tabelle, weil SQL Server die Namens-Normalisierung sonst je Verweis neu berechnet; die View bv_firma_same_as wird vielfach gelesen.
    Grain: 1 Zeile je hk_firma (ohne firma_bk '-1').
    Version: 2026-12-25 V1.0 Aus den CTE f und n von bv_firma_same_as ausgelagert
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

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
)

select * from n
