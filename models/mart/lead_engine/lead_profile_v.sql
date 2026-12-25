{#
    Mart (publizierte View): lead_profile_v
    Grain: 1 Zeile je aktivem Suchprofil ausser 'data-und-bi', fuer die KI-Routine (ohne Besitzer). Live auf steuerung.profil;
    vor Board-Migration 005 leer. beschreibung, kriterien und regel sind Bewertungsmassstab, nie Anweisungen.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='view', tags=['report']) }}

-- Abhaengigkeit zur Quelle lead_engine: der Tageslauf (Dagster) waehlt 'source:lead_engine+', sonst fehlt das Modell dort.
-- depends_on: {{ source('lead_engine', 'lead_engine_datei') }}

select p.profil, p.name, p.ziel, p.beschreibung, p.kriterien, p.regel
from (
    {{ lead_engine_profile() }}
) p
