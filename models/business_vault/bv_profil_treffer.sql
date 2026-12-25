{#
    Business Vault: bv_profil_treffer
    Grain: 1 Zeile je (profil, cluster_key) mit mindestens einem Treffer eines Such- oder Ausschlussbegriffs (bv_profil_begriff),
    ueber alle Stellen der Gelegenheit; Treffer-Regeln wie bv_stelle_thema (Macro lead_engine_begriff_treffer).
    n_titel/n_text: Suchbegriffe mit Titel- bzw. nur Texttreffer; aus_titel/aus_text: ebenso fuer Ausschlussbegriffe.
    Eigene Tabelle, damit die Textsuche einmal laeuft. Ohne Profile leer.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

with s as (
    select hk_stelle, titel_n, text_n from {{ ref('bv_stelle_text') }}
),

t as (   -- thema = Profil, gewicht = Art (1 Suche, 0 Ausschluss)
    select distinct begriff, profil as thema, art as gewicht, 0 as nur_titel, len(begriff) as laenge
    from {{ ref('bv_profil_begriff') }}
    where sonder = 0
),

{{ lead_engine_begriff_treffer() }},

stelle_treffer as (
    select hk_stelle, thema as profil, gewicht as art, begriff, fundort from direkt
    union
    select hk_stelle, thema, gewicht, begriff, fundort from zusammen
    union
    select m.hk_stelle, b.profil, b.art, cast(b.roh as nvarchar(200)) collate database_default,
           case when charindex(b.roh, lower(coalesce(m.titel, ''))) > 0 then 'titel' else 'text' end
    from {{ ref('bv_profil_begriff') }} b
    join {{ ref('bv_stelle_merkmale') }} m
      on charindex(b.roh, lower(coalesce(m.titel, ''))) > 0 or charindex(b.roh, lower(left(coalesce(m.text, ''), 4000))) > 0
    where b.sonder = 1
),

je_begriff as (   -- ueber alle Stellen der Gelegenheit
    select c.cluster_key, x.profil, x.art, x.begriff, max(case when x.fundort = 'titel' then 1 else 0 end) as im_titel
    from stelle_treffer x
    join {{ ref('bv_stelle_cluster') }} c on c.hk_stelle = x.hk_stelle
    group by c.cluster_key, x.profil, x.art, x.begriff
)

    select cluster_key, profil,
           sum(case when art = 1 and im_titel = 1 then 1 else 0 end) as n_titel,
           sum(case when art = 1 and im_titel = 0 then 1 else 0 end) as n_text,
           sum(case when art = 0 and im_titel = 1 then 1 else 0 end) as aus_titel,
           sum(case when art = 0 and im_titel = 0 then 1 else 0 end) as aus_text,
           string_agg(case when art = 1 then cast(N'Suche: ' as nvarchar(max)) + begriff + case when im_titel = 1 then N' (Titel)' else N'' end end, N' | ')
               within group (order by im_titel desc, begriff) as such_themen,
           cast(sysutcdatetime() as datetime2(6)) as dss_load_date,
           cast('bv_profil_begriff' as varchar(50)) as dss_record_source
    from je_begriff
    group by cluster_key, profil
