{#
    Mart (Tabelle, Tageslauf): lead_firma_kennung
    Zweck: firma_id ist MD5 von master_firma_bk (bv_firma_same_as; Rang 'fn:' vor 'd:' vor 'n:' vor '<quelle>:<bk>'). Bekommt eine Firma eine
           Firmenbuchnummer oder Domain, wechselt ihre firma_id. Die Tabelle nennt zu jeder moeglichen alten Kennung die heutige, damit das Board
           seine Zeilen in steuerung nachzieht.
    Kandidaten je hk_firma: 'd:' + eigene Domain, 'd:' + Domain ueber den Namen (name>domain), 'n:' + name_norm, '<quelle>:<bk>'.
           Alte 'fn:'-Kennungen (korrigierte Firmenbuchnummer) sind nicht dabei.
    Aufgenommen nur, wenn die alte Kennung auf genau eine heutige firma_id zeigt und selbst keine heutige firma_id (mehr) ist.
    Grain: 1 Zeile je hk_firma und alter Kennung.
    Die Schluessel werden wie in bv_firma_same_as als nvarchar gebildet, sonst ergaebe MD5 andere Werte.
    bv_firma_same_as ist teuer und wird nur einmal gelesen: die heutige Kennung laeuft als Kandidat 'heute' mit.
    Quellen: bv_firma_same_as, bv_firma_same_as_basis
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['report']) }}

with name_domain as (   -- wie name_domain in bv_firma_same_as
    select name_norm, min(domain) as domain
    from {{ ref('bv_firma_same_as_basis') }}
    where domain is not null and name_norm <> ''
    group by name_norm
),

kandidat as (
    select f.hk_firma, a.art,
           convert(varchar(32), hashbytes('MD5', a.schluessel), 2)          as kennung,
           convert(varchar(32), hashbytes('MD5', f.master_firma_bk), 2)     as firma_id
    from {{ ref('bv_firma_same_as') }} f
    left join name_domain nd on nd.name_norm = f.name_norm
    cross apply (values
        ('heute',  cast(f.master_firma_bk as nvarchar(4000))),
        ('d',      cast('d:' + f.domain as nvarchar(4000))),
        ('d',      cast('d:' + nd.domain as nvarchar(4000))),
        ('n',      cast('n:' + nullif(f.name_norm, '') as nvarchar(4000))),
        ('quelle', cast(f.collision_code + ':' + f.firma_bk as nvarchar(4000)))
    ) a(art, schluessel)
    where a.schluessel is not null
),

geprueft as (
    select k.*,
           min(k.firma_id) over (partition by k.kennung)                                as firma_id_min,
           max(k.firma_id) over (partition by k.kennung)                                as firma_id_max,
           max(case when k.art = 'heute' then 1 else 0 end) over (partition by k.kennung) as ist_heutige
    from kandidat k
)

select
    hk_firma,
    kennung                                             as alt_firma_id,
    min(art)                                            as alt_art,
    firma_id,
    cast(getdate() as datetime2(6))                     as dss_load_date,
    cast('bv_firma_same_as' as varchar(50))             as dss_record_source
from geprueft
where ist_heutige = 0 and firma_id_min = firma_id_max
group by hk_firma, kennung, firma_id
