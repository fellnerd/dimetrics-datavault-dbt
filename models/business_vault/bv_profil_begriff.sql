{#
    Business Vault: bv_profil_begriff
    Grain: 1 Zeile je (profil, art, roh): Such- (art 1) und Ausschlussbegriffe (art 0) der aktiven Suchprofile ausser 'data-und-bi'.
    Die Begriffe sind Benutzereingaben (steuerung.profil.suche, JSON): nur Zeichenketten, 2 bis 60 Zeichen.
    begriff: normalisiert wie Titel und Text (bv_stelle_text). sonder = 1: der Begriff enthaelt # oder + ("C#", "C++"); die Normalisierung
    wuerde ihn verstuemmeln, er wird als Zeichenkette im unveraenderten Titel/Text gesucht (roh).
    Eigene Tabelle, damit die Normalisierung nicht je Vergleich neu berechnet wird. Ohne steuerung.profil leer.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

-- Abhaengigkeit zur Quelle lead_engine: der Tageslauf (Dagster) waehlt 'source:lead_engine+', sonst fehlt das Modell dort.
-- depends_on: {{ source('lead_engine', 'lead_engine_datei') }}

with profil as (
    {{ lead_engine_profile() }}
),

eingabe as (
    select p.profil, x.art, lower(ltrim(rtrim(x.wert))) as roh
    from profil p
    cross apply (select 1 as art, j.[value] as wert from openjson(p.suche, '$.begriffe') j where j.[type] = 1
                 union all
                 select 0, j.[value] from openjson(p.suche, '$.ausschluesse') j where j.[type] = 1) x
    where len(ltrim(rtrim(x.wert))) between 2 and 60
),

norm as (
    select profil, art, cast(roh as nvarchar(60)) as roh,
           cast(case when roh like '%[#+]%' then 1 else 0 end as int) as sonder,
           cast(ltrim(rtrim({{ lead_engine_text_norm('roh') }})) as nvarchar(200)) as begriff
    from eingabe
)

select distinct profil, art, roh, sonder, cast(begriff as nvarchar(200)) collate Latin1_General_BIN2 as begriff,
       cast(sysutcdatetime() as datetime2(6)) as dss_load_date,
       cast('steuerung_profil' as varchar(50)) as dss_record_source
from norm
where begriff <> ''
