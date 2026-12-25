{#- Der Nachzug des Boards (gelegenheit_id gewechselt) kann die alte Statuszeile nicht loeschen: Er leert sie auf 'neu' mit geaendert_von 'nachzug'.
    Solche Zeilen sind keine Entscheidung und unterbrechen keine. -#}
{% macro lead_engine_ohne_nachzug_rest(alias) %} and not ({{ alias }}.geaendert_von = 'nachzug' and {{ alias }}.status = 'neu'){% endmacro %}
