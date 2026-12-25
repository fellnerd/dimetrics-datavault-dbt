{#- KI-Urteile aus landing.lead_engine_ki_bewertung, gelegenheit_id auf die heutige ID umgesetzt (lead_gelegenheit_kennung).
    Geklammerte Unterabfrage mit allen Spalten der Eingangstabelle (lead_engine_ki_bewertung_tabelle); der Alias folgt beim Aufruf.
    So gilt je Gelegenheit das juengste Urteil ueber alte und neue ID. -#}
{% macro lead_engine_ki_urteile() -%}
(select b.bewertung_id, coalesce(kz.gelegenheit_id, b.gelegenheit_id) as gelegenheit_id,
        b.ki_einstufung, b.ki_score, b.ki_begruendung, b.ki_anlass, b.ki_naechster_schritt, b.ki_baustein,
        b.vorscore_bei_bewertung, b.modell, b.lauf_id, b.bewertet_am
 from {{ source('lead_engine', 'lead_engine_ki_bewertung') }} b
 left join {{ ref('lead_gelegenheit_kennung') }} kz on kz.alt_gelegenheit_id = b.gelegenheit_id)
{%- endmacro %}
