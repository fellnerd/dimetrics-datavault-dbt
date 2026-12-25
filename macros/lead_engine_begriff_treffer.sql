{% macro lead_engine_begriff_treffer() %}
{#- CTEs endung, kandidat, direkt, zusammen: Begriffe gegen normalisierte Titel/Texte (Treffer-Regeln siehe bv_stelle_thema).
    Erwartet davor die CTEs s (hk_stelle, titel_n, text_n) und t (begriff, thema, gewicht, nur_titel, laenge); Ergebnis: union aus direkt und zusammen.
    Genutzt von bv_stelle_thema (Themen der Bewertung) und bv_profil_treffer (Begriffe der Suchprofile). -#}
endung as (
    select cast(e as nvarchar(10)) collate Latin1_General_BIN2 as e from (values (''), ('in'), ('innen'), ('en'), ('n'), ('s'), ('e'), ('er'), ('ern')) v(e)
),

kandidat as (   -- grober Vorfilter: Begriff kommt irgendwo vor
    select s.hk_stelle, t.begriff, t.thema, t.gewicht, t.nur_titel, t.laenge, s.titel_n, s.text_n,
           case when charindex(t.begriff, s.titel_n) > 0 then 1 else 0 end as im_titel,
           case when t.nur_titel = 0 and charindex(t.begriff, s.text_n) > 0 then 1 else 0 end as im_text
    from s cross join t
    where charindex(t.begriff, s.titel_n) > 0
       or (t.nur_titel = 0 and charindex(t.begriff, s.text_n) > 0)
),

direkt as (
    select k.hk_stelle, k.thema, cast(k.begriff as nvarchar(200)) collate database_default as begriff, k.gewicht,
           case when exists (select 1 from endung en
                              where k.im_titel = 1 and (k.laenge >= 4 or en.e = '')
                                and charindex(case when k.laenge >= 6 then '' else ' ' end + k.begriff + en.e + ' ', k.titel_n) > 0) then 'titel'
                else 'text' end as fundort
    from kandidat k
    where exists (select 1 from endung en
                   where (k.laenge >= 4 or en.e = '')
                     and ((k.im_titel = 1
                          and charindex(case when k.laenge >= 6 then '' else ' ' end + k.begriff + en.e + ' ', k.titel_n) > 0)
                      or (k.im_text = 1
                          and charindex(case when k.laenge >= 6 then '' else ' ' end + k.begriff + en.e + ' ', k.text_n) > 0)))
),

zusammen as (   -- Zusammenschreibung im Titel: "power bi" trifft auch "PowerBI" (Begriffe mit Leerzeichen, zusammengeschrieben ab 7 Zeichen)
    select s.hk_stelle, t.thema, cast(t.begriff as nvarchar(200)) collate database_default as begriff, t.gewicht, 'titel' as fundort
    from s cross join t
    where t.begriff like '% %'
      and len(replace(t.begriff, ' ', '')) >= 7
      and charindex(replace(t.begriff, ' ', ''), replace(s.titel_n, ' ', '')) > 0   -- ohne Wortgrenze: Zusammenschreibung ist ein Kompositum
)
{%- endmacro %}
