---
title: "Information Mart"
aliases:
  - "Information Mart"
tags:
  - architektur/information-mart
  - typ/inhaltsverzeichnis
---
[Dokumentation](../../README.md) › [Mandanten-Architektur & Projekt](../00-mandant-architektur.md)

# Information Mart

Star Schemas je Domäne — Kopien aus `design/mart/er-mart-<domain>.mmd`. Muster: [Objekte anlegen → Mart](../../02-entwickler/04-objekte-anlegen/mart/00-mart.md).

## Inhalt

| Domäne | Schema | Diagramm | Berechtigte Gruppe |
|--------|--------|----------|--------------------|
| <Domäne> | `mart_<domain>` | *(Diagramm verlinken)* | `<gruppen-prefix>-<bereich>-ro` |

## Lead-Engine: KI-Urteil bei geänderter gelegenheit_id

Die `gelegenheit_id` im Standardprofil hängt am Firmen-Master und ändert sich, sobald die Firma Domain oder Firmenbuchnummer bekommt. `lead_gelegenheit_kennung` ordnet alte IDs mit Urteil eindeutig der heutigen ID zu; die Views lesen die Urteile darüber (`lead_engine_ki_urteile`), es gilt das jüngste über alte und neue ID.

## Lead-Engine: Suchprofile je Benutzer

Die bestehende Pipeline gehört zum Standardprofil `data-und-bi`. Weitere Profile (`steuerung.profil`, Board-Migration 005) haben einen eigenen Weg auf demselben Business Vault.

| Objekt (`mart_lead_engine`) | Inhalt |
|---|---|
| `lead_profil_gelegenheiten` (Tabelle) und `_v` | je Profil und Gelegenheit, eigener Vorscore aus den Begriffen; View: `profil` + Spalten von `lead_gelegenheiten_v` |
| `lead_profil_firmen` (Tabelle) und `_v` | je Profil und Firma; View: `profil` + Spalten von `lead_firmen_v` |
| `lead_profile_v` | aktive Profile für die KI-Bewertung |
| `lead_profil_ki_offen_v` | Arbeitsliste der KI-Bewertung je Profil |

- Urteile: `landing.lead_engine_profil_bewertung` (nur Einfügen).
- Stellen, deren Sichtungen ausschließlich `p-…`-Profile nennen, sind im Standardprofil ausgeschlossen.
- Neue oder geänderte Profile wirken auf die Tabellen erst mit dem nächsten dbt-Lauf; Status, Urteile und Firmensperre sind live.
- Vor Migration 005 bleiben die Profil-Objekte leer. Nach der Migration ist ein dbt-Lauf nötig (Profil-Filter in den Alt-Views).
