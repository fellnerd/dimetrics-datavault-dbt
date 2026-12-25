{% macro lead_engine_name_norm(spalte) %}
{#- Firmenname normalisiert fuer den Abgleich: klein, Sonderzeichen zu Leerzeichen, Rechtsformen entfernt
    (GmbH, AG, KG, Co, Gesellschaft m.b.H., GesmbH, e.U., OG, regGenmbH, ...), Mehrfach-Leerzeichen zusammengefasst.
    Verwendung: {{ lead_engine_name_norm('f.firma_name') }} -#}
{%- set zeichen = ['.', ',', ';', ':', '&', '/', '(', ')', '-', '+', "''", '"', '_', '|', '!', '?', '*', '#', '[', ']', '@'] -%}
{%- set formen = ['gesellschaft m b h', 'ges m b h', 'gesmbh', 'gmbh', 'reg gen m b h', 'reggenmbh', 'e u', 'ag', 'kg', 'kgaa', 'ohg', 'og', 'se', 'ug', 'co', 'ltd', 'inc', 'llc', 'vvag'] -%}
{%- set ns = namespace(e="(' ' + lower(coalesce(" ~ spalte ~ ", '')) + ' ')") -%}
{%- set ns.e = "replace(" ~ ns.e ~ ", char(160), ' ')" -%}
{%- for z in zeichen -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '" ~ z ~ "', ' ')" -%}{%- endfor -%}
{%- for i in range(4) -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '  ', ' ')" -%}{%- endfor -%}
{%- for r in range(2) -%}{%- for f in formen -%}{%- set ns.e = "replace(" ~ ns.e ~ ", ' " ~ f ~ " ', ' ')" -%}{%- endfor -%}{%- endfor -%}
ltrim(rtrim({{ ns.e }}))
{%- endmacro %}

{% macro lead_engine_titel_norm(spalte) %}
{#- Stellentitel normalisiert fuer den Cluster: klein, ohne Geschlechtszusaetze ((m/w/d), (all genders), ...), ohne Satzzeichen.
    Verwendung: {{ lead_engine_titel_norm('s.titel') }} -#}
{%- set zeichen = ['.', ',', ';', ':', '&', '/', '(', ')', '-', '+', "''", '"', '_', '|', '!', '?', '*', '#', '[', ']', '@'] -%}
{%- set zusaetze = ['m w d', 'w m d', 'm f d', 'f m d', 'm w x', 'm w divers', 'all genders', 'all gender', 'gn', 'd m w', 'm w'] -%}
{%- set ns = namespace(e="(' ' + lower(coalesce(" ~ spalte ~ ", '')) + ' ')") -%}
{%- set ns.e = "replace(replace(" ~ ns.e ~ ", char(160), ' '), nchar(173), '')" -%}
{%- for z in zeichen -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '" ~ z ~ "', ' ')" -%}{%- endfor -%}
{%- for i in range(4) -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '  ', ' ')" -%}{%- endfor -%}
{%- for r in range(2) -%}{%- for f in zusaetze -%}{%- set ns.e = "replace(" ~ ns.e ~ ", ' " ~ f ~ " ', ' ')" -%}{%- endfor -%}{%- endfor -%}
ltrim(rtrim({{ ns.e }}))
{%- endmacro %}

{% macro lead_engine_domain(url) %}
{#- Domain aus einer URL: ohne Protokoll, ohne www., ohne Pfad, klein. Leer -> NULL.
    Verwendung: {{ lead_engine_domain('fp.website_url') }} -#}
nullif(lower(case when charindex('/', replace(replace(replace({{ url }}, 'https://', ''), 'http://', ''), 'www.', '') + '/') > 0
                  then left(replace(replace(replace({{ url }}, 'https://', ''), 'http://', ''), 'www.', ''),
                            charindex('/', replace(replace(replace({{ url }}, 'https://', ''), 'http://', ''), 'www.', '') + '/') - 1)
                  end), '')
{%- endmacro %}

{% macro lead_engine_text_norm(spalte) %}
{#- Text fuer den Begriffsabgleich: klein, Bindestrich/Unterstrich/Satzzeichen/Zeilenumbrueche zu Leerzeichen
    (Leerzeichen und Bindestrich sind gleichwertig), Mehrfach-Leerzeichen zusammengefasst, mit Leerzeichen an beiden Enden.
    Verwendung: {{ lead_engine_text_norm('m.titel') }} -#}
{%- set zeichen = ['-', '_', '.', ',', ';', ':', '&', '/', '\\', '(', ')', '+', "''", '"', '|', '!', '?', '*', '#', '[', ']', '@', '=', '<', '>', '%', '$', '~', '•', '–', '—'] -%}
{%- set ns = namespace(e="(' ' + lower(coalesce(" ~ spalte ~ ", '')) + ' ')") -%}
{%- set ns.e = "replace(replace(replace(replace(" ~ ns.e ~ ", char(160), ' '), char(9), ' '), char(10), ' '), char(13), ' ')" -%}
{%- for z in zeichen -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '" ~ z ~ "', ' ')" -%}{%- endfor -%}
{%- for i in range(5) -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '  ', ' ')" -%}{%- endfor -%}
{{ ns.e }}
{%- endmacro %}

{% macro lead_engine_fn_norm(spalte) %}
{#- Firmenbuchnummer normalisiert: klein, ohne Leerzeichen/Bindestrich/Praefix "fn", ohne fuehrende Nullen ("088983 h" = "88983h").
    Verwendung: {{ lead_engine_fn_norm('imp.fn') }} -#}
{%- set v = "lower(replace(replace(replace(" ~ spalte ~ ", ' ', ''), '-', ''), 'fn', ''))" -%}
nullif(substring({{ v }}, patindex('%[^0]%', {{ v }} + 'x'), 30), '')
{%- endmacro %}

{% macro lead_engine_ausschreibung_titel(spalte) %}
{#- Titel einer Ausschreibung ohne den Vorsatz von TED: "Österreich – IT-Dienste: Beratung, ... – DWH-Dienstleistungen 2026" -> "DWH-Dienstleistungen 2026".
    TED stellt jedem Titel Laenderliste und CPV-Bezeichnung voran (Trenner: Leerzeichen, Halbgeviertstrich U+2013, Leerzeichen); die CPV-Bezeichnung ist kein
    Titeltext des Auftraggebers. Entfernt wird nur, wenn Österreich/Austria vor dem ersten Trenner steht und nach dem zweiten noch Text folgt; sonst bleibt der
    Titel, wie er ist. Weitere Trenner im Titel selbst bleiben. Ein fuehrendes "- " des Resttitels entfaellt. NULL bleibt NULL.
    Verwendung: {{ lead_engine_ausschreibung_titel('te.titel') }} -#}
{%- set tr = "(N' ' + nchar(8211) + N' ')" -%}
{%- set p1 = "charindex(" ~ tr ~ ", " ~ spalte ~ ")" -%}
{%- set p2 = "charindex(" ~ tr ~ ", " ~ spalte ~ ", " ~ p1 ~ " + 3)" -%}
{%- set rest = "ltrim(rtrim(substring(" ~ spalte ~ ", " ~ p2 ~ " + 3, 4000)))" -%}
case when {{ p1 }} > 0 and {{ p2 }} > 0 and {{ rest }} <> ''
          and (charindex(N'Österreich', {{ spalte }}) between 1 and {{ p1 }} or charindex(N'Austria', {{ spalte }}) between 1 and {{ p1 }})
     then case when {{ rest }} like '- _%' then ltrim(substring({{ rest }}, 3, 4000)) else {{ rest }} end
     else {{ spalte }} end
{%- endmacro %}

{% macro lead_engine_portal_firma(spalte) %}
{#- Vergleichsname einer Firma fuer die Stellenportale: wie lead_engine_name_norm, ohne Standortzusatz " filiale ..." bzw. " zentrale ..."
    ("CANCOM Austria AG Filiale Leonding" -> "cancom austria"). Verwendung: {{ lead_engine_portal_firma('f.firma_name') }} -#}
{%- set n = lead_engine_name_norm(spalte) -%}
rtrim(left({{ n }}, coalesce(nullif(charindex(' filiale ', {{ n }}), 0), nullif(charindex(' zentrale ', {{ n }}), 0), 4000)))
{%- endmacro %}

{% macro lead_engine_titel_vergleich(titel_norm, firma_norm) %}
{#- Vergleichstitel fuer dieselbe Anzeige auf verschiedenen Portalen, auf Basis von lead_engine_titel_norm (nicht fuer den Cluster-Schluessel selbst):
    Halbgeviert-/Geviertstrich zu Leerzeichen, der Anhang " bei <Firma>" entfaellt (StepStone), weitere Geschlechtszusaetze ((w/m/x), (f/m/div), ...) entfallen.
    Verwendung: {{ lead_engine_titel_vergleich('m.titel_norm', 'm.firma_norm') }} -#}
{%- set t = "(' ' + replace(replace(" ~ titel_norm ~ ", nchar(8211), ' '), nchar(8212), ' ') + ' ')" -%}
{%- set wort = "left(" ~ firma_norm ~ ", charindex(' ', " ~ firma_norm ~ " + ' ') - 1)" -%}
{%- set bei = "charindex(' bei ' + " ~ wort ~ " + ' ', " ~ t ~ ")" -%}
{%- set ns = namespace(e="(case when " ~ bei ~ " > 1 then left(" ~ t ~ ", " ~ bei ~ ") else " ~ t ~ " end)") -%}
{%- for z in ['m w d', 'w m d', 'm f d', 'f m d', 'w m x', 'm f x', 'f m x', 'm w x', 'f m div', 'm f div', 'w m div', 'm w div', 'w m', 'm f', 'f m', 'm w'] -%}
{%- set ns.e = "replace(" ~ ns.e ~ ", ' " ~ z ~ " ', ' ')" -%}
{%- endfor -%}
{%- for i in range(4) -%}{%- set ns.e = "replace(" ~ ns.e ~ ", '  ', ' ')" -%}{%- endfor -%}
ltrim(rtrim({{ ns.e }}))
{%- endmacro %}
