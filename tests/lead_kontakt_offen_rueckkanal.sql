{#- Gesperrte Firmen, abgelehnte Leads, frisch durchsuchte Firmen und Job-Kontakte von der Merkliste duerfen nicht in den Arbeitslisten der Kontakt-Jobs stehen.
    Ausnahme: offene Auftraege (grund 'angefordert') gelten trotz Status, 30-Tage-Frist und Merkliste, aber nie bei gesperrter Firma. -#}
with gesperrt as (
    select firma_id
    from {{ source('steuerung', 'firma_status') }}
    where status = 'gesperrt' and (gesperrt_bis is null or gesperrt_bis >= cast(getdate() as date))
)
select o.firma_id as schluessel, 'Firma gesperrt' as grund
from {{ ref('lead_kontakt_offen_v') }} o
join gesperrt g on g.firma_id = o.firma_id
union all
select o.firma_id, 'Lead abgelehnt oder erledigt'
from {{ ref('lead_kontakt_offen_v') }} o
join {{ source('steuerung', 'gelegenheit_status') }} s on s.gelegenheit_id = o.gelegenheit_id{{ lead_engine_standard_profil('s', 'gelegenheit_status') }}
where s.status in ('kein_fit', 'erledigt') and o.grund <> 'angefordert'
union all
select o.firma_id, 'in den letzten 30 Tagen durchsucht'
from {{ ref('lead_kontakt_offen_v') }} o
join {{ source('steuerung', 'kontakt_suche') }} s on s.firma_id = o.firma_id
where s.gesucht_am >= dateadd(day, -30, sysutcdatetime()) and o.grund <> 'angefordert'
union all
select o.kontakt_id, 'Kontakt bei gesperrter Firma'
from {{ ref('lead_kontakt_bewertung_offen_v') }} o
join gesperrt g on g.firma_id = o.firma_id
union all
select o.kontakt_id, 'Job-Kontakt von der Merkliste'
from {{ ref('lead_kontakt_bewertung_offen_v') }} o
join {{ source('steuerung', 'kontakt') }} k on cast(k.kontakt_id as varchar(20)) = o.kontakt_id and k.herkunft = 'job'
join {{ source('steuerung', 'kontakt_ausschluss') }} a
  on a.firma_id = k.firma_id and a.profil_hash = hashbytes('SHA2_256', cast(lower(k.linkedin_url) as nvarchar(500))){{ lead_engine_standard_profil('a', 'kontakt_ausschluss') }}
where o.grund <> 'angefordert'
