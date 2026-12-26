{#
    Mart (Tabelle, Tageslauf): lead_gelegenheit_kennung
    Grain: 1 Zeile je alter gelegenheit_id mit KI-Urteil oder Eintrag im Board (Status samt Historie, Bewerbung, Auftrag, Kontakt), die heute kein cluster_key mehr
           ist und eindeutig auf eine heutige gelegenheit_id zeigt.
    Zweck: gelegenheit_id = MD5(master_firma_bk|titel_norm). Der Master wechselt von 'n:<name>' oder 'd:<domain>' auf 'd:'/'fn:', sobald eine Firma
           Domain oder Firmenbuchnummer bekommt; das Urteil haengt dann an der alten ID. Die Views lesen die Urteile ueber diese Zuordnung
           (Macro lead_engine_ki_urteile). Das Board liest lead_gelegenheit_kennung_v und zieht seine Zeilen nach.
    Ermittlung: je Firma die frueher moeglichen Master ('<quelle>:<bk>', 'n:<name>', 'd:<Domain>': die eigene, sonst die ueber den Namen uebernommene), damit und mit titel_norm den
           alten Schluessel nachrechnen (MD5 ueber nvarchar wie in bv_stelle_cluster). Zeigt eine alte ID auf mehrere heutige, fehlt sie.
    Schluessel: alt_gelegenheit_id (char(32), PK).
    Laufzeit: Hash Joins sind vorgegeben (unter 1 Sekunde); ohne sie rechnet SQL Server die Schluessel verschachtelt neu (ueber 15 Sekunden).
    Quellen: landing.lead_engine_ki_bewertung, steuerung.gelegenheit_status, .bewerbung, .ki_auftrag, .kontakt, bv_stelle_cluster, link_stelle_firma, bv_firma_same_as_basis
    Version: 2026-12-25 V1.0 Erste Fassung
    Version: 2026-12-25 V1.1 auch IDs mit Status im Board (fuer lead_massstab_v)
    Version: 2026-12-26 V1.2 auch IDs aus Bewerbungen, Auftraegen, Kontakten und der Status-Historie (Nachzug im Board)
    Version: 2026-12-26 V1.3 auch der fruehere Master <quelle>:<bk> (Firma ohne Namen und Domain)
#}
{{ config(materialized='table', as_columnstore=false, tags=['report'],
          post_hook=["{{ lead_engine_tabelle_schluessel('alt_gelegenheit_id', 'char(32)', none, 1) }}", "{{ lead_engine_tabelle_schluessel('alt_gelegenheit_id', 'char(32)', none, 2) }}"]) }}

{#- Board-Tabellen mit gelegenheit_id; fehlt eine (Board-Migration noch nicht gelaufen), entfaellt sie -#}
{%- set board_tabellen = [] %}
{%- for t in ['bewerbung', 'ki_auftrag', 'kontakt'] %}
    {%- if lead_engine_hat_spalte(t, 'gelegenheit_id') %}{% do board_tabellen.append(t) %}{% endif %}
{%- endfor %}

with alt as (   -- bewertete oder im Board verwendete IDs, die heute kein cluster_key mehr sind
    select k.gelegenheit_id
    from (select cast(gelegenheit_id as varchar(200)) as gelegenheit_id from {{ source('lead_engine', 'lead_engine_ki_bewertung') }}
          union
          select cast(gelegenheit_id as varchar(200)) from {{ source('steuerung', 'gelegenheit_status') }} for system_time all
          {%- for t in board_tabellen %}
          union
          select cast(gelegenheit_id as varchar(200)) from {{ source('steuerung', t) }} where gelegenheit_id is not null
          {%- endfor %}) k
    left hash join (select distinct cluster_key from {{ ref('bv_stelle_cluster') }}) c on c.cluster_key = k.gelegenheit_id
    where c.cluster_key is null
),

name_domain as (   -- wie in bv_firma_same_as: diese Domain uebernimmt eine Firma ohne eigene ('name>domain')
    select name_norm, min(domain) as domain
    from {{ ref('bv_firma_same_as_basis') }}
    where domain is not null and name_norm <> ''
    group by name_norm
),

kandidat as (   -- moegliche fruehere Master je Firma (union entfernt doppelte)
    select hk_firma, cast('n:' + name_norm as nvarchar(4000)) as kand
    from {{ ref('bv_firma_same_as_basis') }}
    where name_norm <> ''
    union
    select a.hk_firma, cast('d:' + coalesce(a.domain, nd.domain) as nvarchar(4000))
    from {{ ref('bv_firma_same_as_basis') }} a
    left hash join name_domain nd on nd.name_norm = a.name_norm
    where coalesce(a.domain, nd.domain) is not null
    union                               -- Firma ohne Namen und Domain: Master war '<quelle>:<bk>'
    select hk_firma, cast(collision_code + ':' + firma_bk as nvarchar(4000))
    from {{ ref('bv_firma_same_as_basis') }}
),

link_aktuell as (   -- heutige Firma der Stelle, wie in bv_stelle_merkmale
    select x.hk_stelle, x.hk_firma
    from (select l.hk_stelle, l.hk_firma,
                 row_number() over (partition by l.hk_stelle order by l.dss_load_date desc, l.hk_firma) as rn
          from {{ ref('link_stelle_firma') }} l) x
    where x.rn = 1
),

schluessel as (   -- je heutiger Stelle alle nachgerechneten Schluessel
    select c.cluster_key, convert(char(32), hashbytes('MD5', m.kand + '|' + c.titel_norm), 2) as alt_key
    from {{ ref('bv_stelle_cluster') }} c
    inner hash join link_aktuell l on l.hk_stelle = c.hk_stelle
    inner hash join kandidat m on m.hk_firma = l.hk_firma
    where c.titel_norm <> ''
),

treffer as (
    select distinct i.gelegenheit_id as alt_gelegenheit_id, s.cluster_key as gelegenheit_id
    from schluessel s
    inner hash join alt i on i.gelegenheit_id = s.alt_key
)

select
    cast(alt_gelegenheit_id as char(32))                                         as alt_gelegenheit_id,
    min(gelegenheit_id)                                                          as gelegenheit_id,
    cast(getdate() as datetime2(6))                                              as dss_load_date,
    cast('bv_stelle_cluster' as varchar(50))                                     as dss_record_source
from treffer
group by alt_gelegenheit_id
having count(*) = 1
