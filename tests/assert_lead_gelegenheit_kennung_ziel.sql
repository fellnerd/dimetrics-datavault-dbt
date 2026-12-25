{#- Die Zuordnung alter IDs muss auf eine heutige Gelegenheit zeigen, und die alte ID darf selbst keine mehr sein. -#}
select z.alt_gelegenheit_id, z.gelegenheit_id
from {{ ref('lead_gelegenheit_kennung') }} z
where not exists (select 1 from {{ ref('bv_stelle_cluster') }} c where c.cluster_key = z.gelegenheit_id)
   or exists (select 1 from {{ ref('bv_stelle_cluster') }} c where c.cluster_key = z.alt_gelegenheit_id)
