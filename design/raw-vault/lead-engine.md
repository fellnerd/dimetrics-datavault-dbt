# Raw Vault: Lead-Engine

Quelle: `design/implementierungsplan.md`. Kollisionscode je Quelle (`karriere`, `theirstack`, `website`, `freelancer`, `adzuna`, `ted`, `freelancermap`, `vergabe`, `hays`, `stepstone`, `derstandard`; freelancer und ted ohne Firma/Link) in allen Hash Keys.

```mermaid
erDiagram
    hub_stelle ||--o{ link_stelle_firma : hk_stelle
    hub_firma ||--o{ link_stelle_firma : hk_firma
    hub_stelle ||--o{ sat_stelle__karriere : hk_stelle
    hub_stelle ||--o{ sat_stelle__theirstack : hk_stelle
    hub_stelle ||--o{ sat_stelle__website : hk_stelle
    hub_stelle ||--o{ sat_stelle__website_detail : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__karriere : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__theirstack : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__website : hk_stelle
    hub_stelle ||--o{ sat_stelle__freelancer : hk_stelle
    hub_firma ||--o{ sat_firma__firmenprofil : hk_firma
    hub_stelle ||--o{ sat_stelle_sichtung__freelancer : hk_stelle
    hub_stelle ||--o{ sat_stelle__freelancermap : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__freelancermap : hk_stelle
    hub_firma ||--o{ sat_firma__freelancermap : hk_firma
    hub_stelle ||--o{ sat_stelle__vergabe : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__vergabe : hk_stelle
    hub_firma ||--o{ sat_firma__vergabe : hk_firma
    hub_stelle ||--o{ sat_stelle__hays : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__hays : hk_stelle
    hub_firma ||--o{ sat_firma__hays : hk_firma
    hub_stelle ||--o{ sat_stelle__stepstone : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__stepstone : hk_stelle
    hub_firma ||--o{ sat_firma__stepstone : hk_firma
    hub_stelle ||--o{ sat_stelle__derstandard : hk_stelle
    hub_stelle ||--o{ sat_stelle_sichtung__derstandard : hk_stelle
    hub_firma ||--o{ sat_firma__derstandard : hk_firma
    hub_firma ||--o{ sat_firma__karriere : hk_firma
    hub_firma ||--o{ sat_firma__theirstack : hk_firma
    hub_firma ||--o{ sat_firma__impressum : hk_firma
    hub_firma ||--o{ sat_firma__firmenbuch : hk_firma
    hub_firma ||--o{ sat_firma__firmenbuch_ereignis : hk_firma
    hub_firma ||--o{ sat_firma__firmenbuch_funktion : "hk_firma (multi-active: funktion_code, pnr)"
    hub_firma ||--o{ sat_firma__jahresabschluss : hk_firma
    hub_gelegenheit ||--o{ sat_gelegenheit__ki_bewertung : hk_gelegenheit
    hub_gelegenheit { char hk_gelegenheit PK
        string collision_code
        string gelegenheit_bk "cluster_key"
        string dss_business_key }
    hub_stelle { char hk_stelle PK
        string collision_code
        string stelle_bk }
    hub_firma { char hk_firma PK
        string collision_code
        string firma_bk }
    link_stelle_firma { char hk_link_stelle_firma PK
        char hk_stelle FK
        char hk_firma FK }
```

Ergänzt 2026-11-03: Firmenbuch (Zuordnung, Veränderungen, Auszug mit Anschrift/Homepage/EUID, Funktionsträger als Multi-Active-Satellit), Jahresabschluss-Kennzahlen und Impressum je Firma; `hub_gelegenheit` (BK = `cluster_key` aus `bv_stelle_cluster`) mit `sat_gelegenheit__ki_bewertung` (historisiert; Eingangstabelle `landing.lead_engine_ki_bewertung`, Quelle der KI-Urteile des Skills lead-bewertung). Weitere Stellen-Satelliten (Adzuna, TED, Details) sind hier nicht einzeln gezeichnet.

Ergänzt 2026-12-25: Quellen `freelancermap` und `vergabe`, ohne neuen Hub oder Link.

| Quelle | BK Stelle | BK Firma | Bemerkung |
|--------|-----------|----------|-----------|
| `freelancermap` | Projekt-ID | normierter Name des Anbieters | Firma ist meist der Vermittler |
| `vergabe`, Art `ausschreibung` | `vergabe_id` | `-1` | Auftraggeber nur Attribut (wie TED); `ted_nummer` verbindet mit der TED-Zeile |
| `vergabe`, Art `zuschlag` | `vergabe_id\|zuschlag\|firma_bk` | Firmenbuchnummer, sonst normierter Name | eine Stelle je Auftragnehmer; natürliche Personen: `-1`, ohne Name und Ort |
| `vergabe`, Art `vorinformation` | `vergabe_id\|vorinformation` | `-1` | nur im Vault, in der Bewertung ausgeschlossen |

```mermaid
flowchart LR
    L[landing.lead_engine_datei] --> B1[base_lead_engine__freelancermap_stelle] --> D1[..._delta] --> S1[stg_lead_engine__freelancermap_stelle]
    L --> B2[base_lead_engine__vergabe_stelle] --> D2[..._delta] --> S2[stg_lead_engine__vergabe_stelle]
    S1 --> F1[..._stelle__firma]
    S2 --> F2[..._stelle__firma]
    S1 & S2 --> HS[hub_stelle, link_stelle_firma, sat_stelle__X, sat_stelle_sichtung__X]
    F1 & F2 --> HF[hub_firma, sat_firma__X]
```

Ergänzt 2026-12-25: Quellen `hays`, `stepstone` und `derstandard`, ohne neuen Hub oder Link. Je Quelle derselbe Datenfluss wie oben (Base, Delta, Staging, FK-Staging, Vault).

| Quelle | BK Stelle | BK Firma | Bemerkung |
|--------|-----------|----------|-----------|
| `hays` | `projekt_id` (mit `/`) | normierter Name (`hays`) | Vermittler: im Business Vault keine Master-Firma, kein Ersatz-Ort |
| `stepstone` | `job_id` | normierter Name, anonym `-1` | StepStone-Firmen-ID nur Attribut; Zeile mit Text gewinnt je Lauf |
| `derstandard` | `stelle_id` | normierter Name, ohne Namen `-1` | |

Zusammenführung: StepStone/derStandard übernehmen den Master der bisherigen Quellen bei gleichem Namen (`bv_firma_same_as`, Regel `name>bestand`) und den Cluster-Schlüssel der bestehenden Anzeige (`bv_stelle_cluster`). Hays-Zwillinge (freelancer.at, freelancermap) über die Titelregel der Projektportale.
