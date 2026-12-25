{#
    Business Vault: bv_stelle_cluster_basis
    Hilfstabelle fuer bv_stelle_cluster: die dort gebrauchten Merkmale je Stelle und der normalisierte Titel, einmal berechnet.
    Eigene Tabelle, weil SQL Server eine CTE mit der teuren Normalisierung je Verweis neu berechnet (bv_stelle_cluster verweist vielfach darauf).
    Grain: 1 Zeile je hk_stelle.
    Version: 2026-12-25 V1.0 Aus der CTE m von bv_stelle_cluster ausgelagert
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

select hk_stelle, quelle, stelle_bk, master_firma_bk, veroeffentlicht_am, erste_sichtung, firma_norm,
       titel_roh as titel,   -- Rohtitel: cluster_key (= gelegenheit_id) darf sich durch die Titelbereinigung nicht aendern
       len(coalesce(text, '')) as text_laenge,
       {{ lead_engine_titel_norm('titel') }} as titel_norm
from {{ ref('bv_stelle_merkmale') }}
