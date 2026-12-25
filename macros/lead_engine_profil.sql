{#
    Suchprofile je Benutzer (Board-Migration 005). dbt laeuft auch ohne die Migration: die Macros pruefen zur Laufzeit, ob Tabelle
    bzw. Spalte im Schema steuerung vorhanden sind. Ohne Verbindung (parse) wird nichts abgefragt.
    Nach der Migration ist ein dbt-Lauf noetig, damit die Views den Profil-Filter bekommen.
#}

{% macro lead_engine_hat_spalte(tabelle, spalte) %}
    {%- if not execute -%}{{ return(false) }}{%- endif -%}
    {%- set rel = adapter.get_relation(database=target.database, schema='steuerung', identifier=tabelle) -%}
    {%- if rel is none -%}{{ return(false) }}{%- endif -%}
    {%- set namen = adapter.get_columns_in_relation(rel) | map(attribute='name') | map('lower') | list -%}
    {{ return(spalte | lower in namen) }}
{% endmacro %}

{% macro lead_engine_standard_profil(alias, tabelle) %}
{#- Alt-Views: nur Zeilen des Standardprofils. Ohne Spalte profil (vor Migration 005) kein Zusatz, Verhalten wie bisher. -#}
    {%- if lead_engine_hat_spalte(tabelle, 'profil') %} and {{ alias }}.profil = 'data-und-bi'{% endif -%}
{% endmacro %}

{% macro lead_engine_profil_tabelle(tabelle, leer) %}
{#- Fuer die Profil-Views: die Board-Tabelle, vor Migration 005 (ohne Spalte profil) eine leere Ersatzmenge mit den Spalten aus 'leer'. -#}
    {%- if lead_engine_hat_spalte(tabelle, 'profil') -%}
    {{ source('steuerung', tabelle) }}
    {%- else -%}
    (select {{ leer }} where 1 = 0)
    {%- endif -%}
{% endmacro %}

{% macro lead_engine_profile() %}
{#- Aktive Suchprofile ausser dem Standardprofil (ohne Besitzer). JSON-Spalten sind Benutzereingaben: ungueltiges JSON wird zu leer.
    Ohne Tabelle steuerung.profil eine leere Menge mit denselben Spalten. -#}
    {%- if lead_engine_hat_spalte('profil', 'profil') %}
    select cast(p.profil as varchar(40)) as profil, cast(p.name as nvarchar(80)) as name, cast(p.ziel as varchar(12)) as ziel,
           cast(p.beschreibung as nvarchar(4000)) as beschreibung,
           cast(case when isjson(p.suche) = 1 then p.suche else '{}' end as nvarchar(max)) as suche,
           cast(case when isjson(p.quellen) = 1 then p.quellen else '[]' end as nvarchar(max)) as quellen,
           cast(p.kriterien as nvarchar(max)) as kriterien,
           cast(p.regel as nvarchar(2000)) as regel
    from {{ source('steuerung', 'profil') }} p
    where p.aktiv = 1 and p.profil <> 'data-und-bi'
    {%- else %}
    select cast(null as varchar(40)) as profil, cast(null as nvarchar(80)) as name, cast(null as varchar(12)) as ziel,
           cast(null as nvarchar(4000)) as beschreibung, cast(null as nvarchar(max)) as suche, cast(null as nvarchar(max)) as quellen,
           cast(null as nvarchar(max)) as kriterien, cast(null as nvarchar(2000)) as regel
    where 1 = 0
    {%- endif %}
{% endmacro %}
