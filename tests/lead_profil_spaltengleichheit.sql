{#- Die Profil-Views muessen nach der Spalte profil exakt die Spalten der Standard-Views haben (Name, Reihenfolge, Typ, Laenge): das Board liest beide gleich. -#}
{%- set paare = [(ref('lead_gelegenheiten_v'), ref('lead_profil_gelegenheiten_v')), (ref('lead_firmen_v'), ref('lead_profil_firmen_v'))] -%}
{% for standard, profil in paare %}
select '{{ profil.identifier }}' as view_name, coalesce(a.name, b.name) as spalte
from (select column_id, name, system_type_id, max_length from sys.columns where object_id = object_id('{{ standard.schema }}.{{ standard.identifier }}')) a
full outer join (select column_id - 1 as column_id, name, system_type_id, max_length from sys.columns
                 where object_id = object_id('{{ profil.schema }}.{{ profil.identifier }}') and column_id > 1) b
  on a.column_id = b.column_id
where a.name is null or b.name is null or a.name <> b.name or a.system_type_id <> b.system_type_id or a.max_length <> b.max_length
{% if not loop.last %}union all{% endif %}
{% endfor %}
