{#
    Business Vault (virtuell): bv_stelle_thema
    Grain: je Stelle x Thema x Begriff mit Treffer. fundort 'titel' (Treffer im Titel, hat Vorrang) oder 'text'.
    Zusammenschreibung: Begriffe mit Leerzeichen (zusammengeschrieben ab 7 Zeichen) treffen im Titel auch zusammengeschrieben ("power bi" = "PowerBI").
    Treffer-Regeln (wie im Collector, relevanz.py): gross/klein egal; Leerzeichen und Bindestrich gleichwertig; Begriffe ab 6 Zeichen
    auch als Teil eines Kompositums (keine linke Wortgrenze, z. B. "Finanzcontroller"), kuerzere nur als eigenes Wort; deutsche
    Endungen (in, innen, en, n, s, e, er, ern) erlaubt. Begriffe mit nur_titel und das Thema 'Negativ' zaehlen nur im Titel.
    Begriffe und Gewichte kommen aus ref_lead_engine__thema (Landing-Quelle suchprofil, juengster Stand), nur aktive Begriffe.
    Titel und Text kommen normalisiert aus bv_stelle_text (einmalig berechnet, Text auf 4.000 Zeichen gekuerzt wie im Mart).
    Materialisierung: Tabelle (Textsuche ueber alle Stellen x Begriffe, binaerer Vergleich Latin1_General_BIN2 auf kleingeschriebenen Texten).
    Version: 2026-10-26 V1.0 Erste Fassung
    Version: 2026-11-04 V1.1 Begriffe bis 3 Zeichen ohne Endungen ("bi" traf "bis", "ki"/"ai" nur als ganzes Wort)
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

with s as (
    select hk_stelle, titel_n, text_n from {{ ref('bv_stelle_text') }}
),

t as (
    select cast(replace(begriff, '-', ' ') as nvarchar(200)) collate Latin1_General_BIN2 as begriff, thema, gewicht,
           case when nur_titel = 1 or thema = 'Negativ' then 1 else 0 end as nur_titel,
           len(replace(begriff, '-', ' ')) as laenge
    from {{ ref('ref_lead_engine__thema') }}
    where aktiv = 1
),

{{ lead_engine_begriff_treffer() }}

select hk_stelle, thema, begriff, gewicht, fundort from direkt
union
select hk_stelle, thema, begriff, gewicht, fundort from zusammen
