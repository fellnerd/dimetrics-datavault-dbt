{#- CTE 'gefunden': je cluster_key der Abrufzeitpunkt (UTC) der ersten Sichtung ueber alle Stellen der Gelegenheit.
    hub_stelle.dss_load_date = fetched_at des ersten Abrufs; der Hub wird nur ergaenzt, der Wert bleibt also ueber alle Laeufe gleich.
    Genutzt von lead_gelegenheiten und lead_profil_gelegenheiten (gefunden_am). -#}
{% macro lead_engine_gefunden_cte() -%}
gefunden as (
    select c.cluster_key, min(h.dss_load_date) as gefunden_am
    from {{ ref('bv_stelle_cluster') }} c
    join {{ ref('hub_stelle') }} h on h.hk_stelle = c.hk_stelle
    group by c.cluster_key
)
{%- endmacro %}
