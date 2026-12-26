{#
    Delta-View: base_lead_engine__website_detail_delta
    Nur Laeufe von base_lead_engine__website_detail, die noch nicht im Vault sind (Macro lead_engine_delta). Die Texte gehoeren zu
    denselben Laeufen wie die Website-Stellen, Wasserstand daher der Sichtungs-Satellit sat_stelle_sichtung__website.
    Erstladung: Solange sat_stelle__website_detail fehlt, gibt es keinen Filter. So kommt die Historie der Texte ohne eigenen Backfill in den Vault.
#}
{{ config(materialized='view', post_hook=["EXEC sp_refreshview '{{ this.schema }}.{{ this.identifier }}'"]) }}
{%- set ziel = adapter.get_relation(database=target.database, schema='vault', identifier='sat_stelle__website_detail') %}
-- SELECT * friert die Spaltenliste beim Erstellen ein: der Hook aktualisiert sie, wenn die Base-Tabelle neue Spalten bekommt.
{% if execute and ziel is none -%}
SELECT * FROM {{ ref('base_lead_engine__website_detail') }}
{%- else -%}
{{ lead_engine_delta('base_lead_engine__website_detail', 'sat_stelle_sichtung__website') }}
{%- endif %}
