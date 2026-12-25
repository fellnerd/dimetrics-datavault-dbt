{#
    Business Vault: bv_stelle_text
    Hilfstabelle fuer bv_stelle_thema: Titel und Text je Stelle einmalig normalisiert (klein, Satzzeichen/Bindestriche zu Leerzeichen,
    Mehrfach-Leerzeichen zusammengefasst, Leerzeichen an beiden Enden). Der Text wird auf die ersten 4.000 Zeichen gekuerzt (wie im Mart).
    Eigene Tabelle, weil SQL Server eine CTE mit der teuren Normalisierung je Begriff neu berechnet (106 Begriffe x 1.800 Stellen).
    Binaere Sortierung (Latin1_General_BIN2) fuer schnelle Zeichenketten-Suche auf den kleingeschriebenen Texten.
    Grain: 1 Zeile je hk_stelle.
    Version: 2026-12-25 V1.1 TED: CPV-Vorsatz im Titel zaehlt nicht
    Version: 2026-10-26 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

select m.hk_stelle,
       cast({{ lead_engine_text_norm('w.titel_wertung') }} as nvarchar(max)) collate Latin1_General_BIN2 as titel_n,
       cast({{ lead_engine_text_norm('left(text, 4000)') }} as nvarchar(max)) collate Latin1_General_BIN2 as text_n
from {{ ref('bv_stelle_merkmale') }} m
-- TED-Titel "Land – CPV-Bezeichnung – Titel": fuer die Wertung zaehlt nur der eigentliche Titel
cross apply (select nullif(charindex(N' – ', m.titel), 0) as p1) a
cross apply (select nullif(charindex(N' – ', m.titel, a.p1 + 3), 0) as p2) b
cross apply (select case when m.quelle = 'ted' and b.p2 is not null then substring(m.titel, b.p2 + 3, 4000) else m.titel end as titel_wertung) w
