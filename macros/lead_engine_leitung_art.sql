{% macro lead_engine_leitung_art(titel_norm, firma_name, ist_vermittler) %}
{#- Leitungsstelle laut Titel: 'daten', 'it' oder NULL (Grundlage fuer die Signale im Lead Engine Board).
    titel_norm: Ergebnis von lead_engine_text_norm(titel) als Spalte (klein, Satzzeichen zu Leerzeichen, Leerzeichen an beiden Enden).
    Ein Leitungswort ist Pflicht. Vermittler und Personalberatungen (Merkmal ist_vermittler oder Firmenname): NULL.
    Die Woerter stehen nur hier. Verwendung: {{ lead_engine_leitung_art('n.titel_n', 's.firma_name', 's.ist_personalvermittlung') }} -#}
{%- set leitung = ['head of ', 'leiter', 'leitung', 'teamlead', 'team lead', 'teamleit', 'bereichsleit', 'abteilungsleit', ' chief ', ' cio '] -%}
{%- set keine_leitung = ['projektleit', 'projekt leit', 'gebietsleit', 'gebietsverkauf', 'betriebsleit', 'filialleit'] -%}
{%- set daten = ['data', 'daten', ' bi ', 'business intelligence', 'analytics', ' dwh ', 'reporting'] -%}
{%- set it = [' it ', 'informationstechnologie', ' cio ', 'information officer', 'digitalisierung'] -%}
{%- set vermittler_namen = ['personalberat', 'personalmanagement', 'personalvermitt', 'manpower', 'hapeko'] -%}
{#- Vor der Pruefung entfernt, damit sie allein nichts ausloesen: ' begleit' enthaelt "leit", Datenschutz und Datenbankbetrieb sind kein Datenthema -#}
{%- set ns = namespace(leitung="replace(" ~ titel_norm ~ ", 'begleit', ' ')", daten=titel_norm, it=titel_norm) -%}
{%- for w in ['datenschutz', 'data center', 'datacenter', 'data centre', 'rechenzentrum', 'database', 'datenbank'] -%}
{%- set ns.daten = "replace(" ~ ns.daten ~ ", '" ~ w ~ "', ' ')" -%}
{%- endfor -%}
{%- for w in [' it controlling', ' it support', ' it service'] -%}
{%- set ns.it = "replace(" ~ ns.it ~ ", '" ~ w ~ "', ' ')" -%}
{%- endfor -%}
cast(case
    when coalesce({{ ist_vermittler }}, 0) = 1 then null
    when {% for w in vermittler_namen %}coalesce({{ firma_name }}, '') like '%{{ w }}%'{% if not loop.last %} or {% endif %}{% endfor %} then null
    when {% for w in keine_leitung %}{{ titel_norm }} like '%{{ w }}%'{% if not loop.last %} or {% endif %}{% endfor %} then null
    when not ({% for w in leitung %}{{ ns.leitung }} like '%{{ w }}%'{% if not loop.last %} or {% endif %}{% endfor %}) then null
    when {% for w in daten %}{{ ns.daten }} like '%{{ w }}%'{% if not loop.last %} or {% endif %}{% endfor %} then 'daten'
    when {% for w in it %}{{ ns.it }} like '%{{ w }}%'{% if not loop.last %} or {% endif %}{% endfor %} then 'it'
end as varchar(5))
{%- endmacro %}
