# Guia d'usuari de ceo-mcp

Aquesta guia explica com instal·lar i fer servir `ceo-mcp`, un conjunt de servidors MCP que permeten a un assistent d'IA consultar el Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió (CEO) i analitzar-ne els microdades. Funciona amb qualsevol assistent compatible amb el protocol MCP: Claude (Claude Code i Claude Desktop), OpenAI Codex, Gemini CLI, Cursor, GitHub Copilot a VS Code i altres.

Està pensada per a investigadors, estudiants i periodistes que treballen amb enquestes del CEO. Un cop instal·lat, no cal saber programar: les preguntes es fan en llenguatge natural i l'assistent tria les eines. La guia mostra igualment les crides que fa l'assistent per sota, perquè és la manera de saber exactament què s'ha calculat.

Tots els exemples són reals. Es van obtenir el desembre de 2026 amb els Baròmetres d'Opinió Política (BOP) de 2025 i 2026. Si repetiu les consultes més endavant, els resultats de les cerques poden canviar perquè el registre s'actualitza; els resultats d'un estudi concret no canvien.

## Índex

1. [Què fa](#1-què-fa)
2. [Instal·lació](#2-installació)
3. [Connectar l'assistent](#3-connectar-lassistent)
4. [Comprovar que funciona](#4-comprovar-que-funciona)
5. [Com s'hi treballa](#5-com-shi-treballa)
6. [Les eines del servidor Python](#6-les-eines-del-servidor-python)
7. [Les eines del servidor R](#7-les-eines-del-servidor-r)
8. [Exemples complets](#8-exemples-complets)
9. [Qüestions metodològiques](#9-qüestions-metodològiques)
10. [Com informar dels resultats](#10-com-informar-dels-resultats)
11. [Resolució de problemes](#11-resolució-de-problemes)
12. [Configuració avançada](#12-configuració-avançada)
13. [Preguntes freqüents](#13-preguntes-freqüents)

---

## 1. Què fa

El REO recull tots els estudis d'opinió de la Generalitat de Catalunya: els del CEO (baròmetres, òmnibus, estudis sociopolítics, etc.) i els que encarreguen altres departaments. De cada estudi en publica:

* **Metadades**: títol, dates del treball de camp, univers, mida de la mostra, error mostral, promotor, mètode de recollida.
* **Documents** en PDF: fitxa tècnica, qüestionaris, informes de resultats i taules estadístiques.
* **Microdades** anonimitzades, quan n'hi ha: normalment un fitxer SPSS (`.sav`), sovint també un CSV.

A més, el CEO publica [microdades acumulades](https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades): fitxers que reuneixen totes les onades d'una sèrie, com ara tots els Baròmetres presencials des del 2014. No són al registre, però els servidors també hi poden treballar (vegeu l'[apartat 6.10](#610-ceo_list_merged_datasets-les-microdades-acumulades)).

El projecte té dos servidors:

| Servidor | Llenguatge | Què fa | Cal? |
|---|---|---|---|
| `ceo` | Python | Cerca al registre, lectura de documents, exploració de variables, estadístics descriptius (freqüències, taules, mitjanes) i sèries d'onades. | Sí |
| `ceo-stats` | R | Estimacions amb el paquet `survey`: errors típics, intervals de confiança, efectes de disseny i proves basades en el disseny. Fa servir automàticament les variables de disseny mostral quan el fitxer en té. | Opcional |

El servidor Python és el punt d'entrada: amb ell es troben els estudis i les variables. El servidor R afegeix la part inferencial. Tots dos comparteixen la carpeta de fitxers descarregats, de manera que un fitxer baixat per un l'aprofita l'altre, i apliquen les mateixes regles de selecció de casos, de manera que els percentatges i les bases coincideixen.

Totes les eines són de només lectura: els servidors no modifiquen res i no necessiten cap compte ni clau d'accés.

### Què aporta respecte de les taules publicades

El CEO ja publica taules de resultats de cada baròmetre. El servidor és útil quan voleu alguna cosa que les taules no donen: un creuament que no s'ha publicat, una submostra (per exemple, només els menors de 35 anys), una mitjana per grups, l'evolució d'una pregunta al llarg de deu anys d'onades, o l'interval de confiança d'una xifra.

---

## 2. Instal·lació

### 2.1 Servidor Python (necessari)

Requisits: Python 3.11 o posterior i [uv](https://docs.astral.sh/uv/), el gestor de paquets que fa servir el projecte.

Per instal·lar `uv`:

```bash
# macOS i Linux
curl -LsSf https://astral.sh/uv/install.sh | sh
```

```powershell
# Windows (PowerShell)
powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
```

Per descarregar el servidor:

```bash
git clone https://github.com/jordi-munoz/ceo-mcp.git
cd ceo-mcp
uv sync
```

`uv sync` crea un entorn virtual dins la carpeta del projecte i hi instal·la les dependències. No toca el Python del sistema.

Apunteu-vos la ruta completa de la carpeta `ceo-mcp`. En els exemples apareix com `/ruta/a/ceo-mcp`.

### 2.2 Servidor R (opcional)

Requisits: R 4.1 o posterior. Des d'R:

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp", subdir = "r")
```

Si ja teniu el repositori clonat, també el podeu instal·lar des del terminal, dins la carpeta `ceo-mcp`:

```bash
R CMD INSTALL r
```

S'instal·la el paquet `ceostats` amb les seves dependències (`haven`, `survey`, `mcptools`, `ellmer`, `jsonlite`, `digest`, `tidyselect`).

Necessitareu la ruta de `Rscript`. A macOS i Linux normalment n'hi ha prou amb `Rscript`. A Windows sovint no és al `PATH`; la ruta és del tipus `C:\Program Files\R\R-4.5.2\bin\Rscript.exe`.

---

## 3. Connectar l'assistent

Tots els assistents necessiten el mateix: l'ordre que llança cada servidor i els seus arguments.

| Servidor | Ordre | Arguments |
|---|---|---|
| `ceo` | `uv` | `run --directory /ruta/a/ceo-mcp ceo-mcp` |
| `ceo-stats` | `Rscript` | `-e ceostats::serve()` |

Afegiu `ceo-stats` només si heu instal·lat el servidor R. Si l'assistent no troba `uv` o `Rscript`, poseu-hi la ruta completa (la dona `which uv` a macOS i Linux, o `where uv` a Windows).

A Windows, escriviu les rutes dins els fitxers JSON amb barres dobles o amb barres normals: `"C:\\Users\\nom\\ceo-mcp"` o `"C:/Users/nom/ceo-mcp"`.

La primera anàlisi d'un estudi en descarrega els microdades, i pot trigar més que el temps d'espera per defecte d'alguns assistents. Quan l'assistent ho permet, els exemples d'aquest apartat l'augmenten.

### Claude Code

```bash
claude mcp add ceo -- uv run --directory /ruta/a/ceo-mcp ceo-mcp
claude mcp add ceo-stats -- Rscript -e "ceostats::serve()"
```

Comproveu-ho amb `claude mcp list`, o amb `/mcp` dins d'una sessió.

### Claude Desktop

A *Settings > Developer > Edit Config* s'obre el fitxer `claude_desktop_config.json` (a Windows, `%APPDATA%\Claude\claude_desktop_config.json`; a macOS, `~/Library/Application Support/Claude/claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "uv",
      "args": ["run", "--directory", "/ruta/a/ceo-mcp", "ceo-mcp"]
    },
    "ceo-stats": {
      "command": "Rscript",
      "args": ["-e", "ceostats::serve()"]
    }
  }
}
```

Si el fitxer ja tenia altres servidors, afegiu-hi aquests dins el mateix bloc `mcpServers`, separats amb una coma. Deseu i **reinicieu Claude Desktop del tot** (tanqueu-lo també des de la safata del sistema).

### OpenAI Codex (CLI i extensió per a l'editor)

```bash
codex mcp add ceo -- uv run --directory /ruta/a/ceo-mcp ceo-mcp
codex mcp add ceo-stats -- Rscript -e "ceostats::serve()"
```

O bé, al fitxer `~/.codex/config.toml`:

```toml
[mcp_servers.ceo]
command = "uv"
args = ["run", "--directory", "/ruta/a/ceo-mcp", "ceo-mcp"]
tool_timeout_sec = 300

[mcp_servers.ceo-stats]
command = "Rscript"
args = ["-e", "ceostats::serve()"]
startup_timeout_sec = 60
tool_timeout_sec = 300
```

Amb `codex mcp list` es veuen els servidors configurats. La CLI i l'extensió de Codex per a l'editor comparteixen aquesta configuració.

### Gemini CLI

Al fitxer `~/.gemini/settings.json` (el temps d'espera és en mil·lisegons):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "uv",
      "args": ["run", "--directory", "/ruta/a/ceo-mcp", "ceo-mcp"],
      "timeout": 300000
    },
    "ceo-stats": {
      "command": "Rscript",
      "args": ["-e", "ceostats::serve()"],
      "timeout": 300000
    }
  }
}
```

Dins de Gemini CLI, `/mcp` mostra els servidors i les eines.

### Cursor

Al fitxer `~/.cursor/mcp.json` (per a tots els projectes) o `.cursor/mcp.json` (per a un sol projecte), amb el mateix bloc `mcpServers` que Claude Desktop.

### VS Code amb GitHub Copilot

Al fitxer `.vscode/mcp.json` del projecte, o a la configuració d'usuari que s'obre amb l'ordre *MCP: Open User Configuration*. Fixeu-vos que la clau és `servers`, no `mcpServers`:

```json
{
  "servers": {
    "ceo": {
      "type": "stdio",
      "command": "uv",
      "args": ["run", "--directory", "/ruta/a/ceo-mcp", "ceo-mcp"]
    },
    "ceo-stats": {
      "type": "stdio",
      "command": "Rscript",
      "args": ["-e", "ceostats::serve()"]
    }
  }
}
```

Les eines estan disponibles en el mode agent de Copilot Chat.

### Altres assistents i connexió per HTTP

Qualsevol altre client MCP es configura amb l'ordre i els arguments de la taula de dalt. Si el client es connecta a una adreça en lloc de llançar el procés, engegueu els servidors en mode HTTP:

```bash
uv run ceo-mcp --http --host 127.0.0.1 --port 8000
Rscript -e "ceostats::serve('http', port = 8001)"
```

---

## 4. Comprovar que funciona

Abans de connectar cap assistent, comproveu que l'ordinador arriba al registre i pot llegir uns microdades:

```bash
uv run ceo-mcp check
```

Per defecte carrega el REO 1169 (BOP, 2a onada 2026). La sortida ha de ser semblant a aquesta:

```
Cache directory: C:\Users\nom\.cache\ceo-mcp
Register reachable: 1314 studies.
REO 1169: Baròmetre d'Opinió Política. 2a onada 2026
  documents: fitxa_tecnica, questionari_1, questionari_2, informe_resultats_1, taules_estadistiques_1, taules_estadistiques_2
  microdata: sav, csv
  loaded https://documents.dadesobertes.gencat.cat/ceo/docs/REO1169_microdades_anonimitzades.sav: 2000 rows, 320 variables
  detected weight: PONDERA
```

Si penseu treballar amb les microdades acumulades dels Baròmetres presencials, descarregueu-les abans amb el mateix ordre. El fitxer fa uns 250 MB, i la descàrrega pot trigar més que el temps que l'assistent espera una eina:

```bash
uv run ceo-mcp check bop_presencial
```

```
Merged dataset bop_presencial: downloading or checking for a new version...
  loaded https://documents.dadesobertes.gencat.cat/ceo/docs/microdades_anonimitzades_bop_presencial.sav: 61838 rows, 1560 variables
  detected weight: PONDERA
  design variables: {'cluster': ['SECCIO_TEORICA', 'ID_RUTA'], 'strata': ['CLUSTER_24', 'CLUSTER_21']}
  waves: 34 (REO 746 to 1169)
```

Per al servidor R, des d'una sessió d'R:

```r
library(ceostats)
ds <- load_study("1169")
svy_frequencies(ds, "SEXE")
```

La primera vegada que s'obre un estudi, el servidor en descarrega els fitxers i els desa a la memòria cau (vegeu l'[apartat 12](#12-configuració-avançada)). Les consultes següents sobre el mateix estudi són immediates, també des de l'altre servidor.

---

## 5. Com s'hi treballa

### El flux recomanat

1. **Trobar l'estudi** amb `ceo_search_studies`, o anar directament a `ceo_get_study` si ja sabeu el número REO.
2. **Llegir el qüestionari** amb `ceo_read_document`, per conèixer la redacció exacta de la pregunta.
3. **Localitzar la variable** amb `ceo_list_variables` i veure'n els codis amb `ceo_describe_variables`.
4. **Analitzar** amb `ceo_frequencies`, `ceo_crosstab` o `ceo_summarize` (Python), o amb `ceo_svy_frequencies`, `ceo_svy_crosstab` o `ceo_svy_mean` (R) si voleu intervals de confiança.

Per a sèries d'onades, el primer pas és `ceo_list_merged_datasets`, i l'anàlisi es fa amb `ceo_trend` (Python) o `ceo_svy_trend` (R).

Aquest flux és a les instruccions del servidor i a la descripció de cada eina, perquè alguns assistents no llegeixen les instruccions generals del servidor. Si ja coneixeu l'estudi i la variable, podeu demanar directament l'anàlisi.

### Python o R?

| Voleu... | Feu servir |
|---|---|
| Percentatges, taules i mitjanes, com les taules del CEO | Python (`ceo_frequencies`, `ceo_crosstab`, `ceo_summarize`) |
| Saber si una diferència és més gran que l'error mostral | R (`ceo_svy_crosstab`, `ceo_svy_mean`) |
| L'interval de confiança d'un percentatge | R (`ceo_svy_frequencies`) |
| L'evolució d'una pregunta onada a onada | Python (`ceo_trend`) o, amb intervals, R (`ceo_svy_trend`) |
| Treballar amb un fitxer CSV sense etiquetes | Python |

Si teniu tots dos servidors connectats, podeu dir a l'assistent quin voleu ("amb intervals de confiança", "amb el servidor R"). Si no ho dieu, triarà segons la pregunta.

### Com fer bones preguntes

L'assistent funciona millor si li doneu la informació que tingueu:

| Menys precís | Més precís |
|---|---|
| "Què pensen els catalans de la independència?" | "Al BOP de la 2a onada de 2026 (REO 1169), quin percentatge vol que Catalunya sigui un Estat independent, sense comptar els NS/NC?" |
| "Com ha evolucionat el suport a la independència?" | "Amb les microdades acumulades dels Baròmetres presencials, dona'm l'evolució d'ACTITUD_INDEPENDENCIA onada a onada, sense NS/NC i amb intervals de confiança." |
| "Els joves són més de dretes?" | "Calcula la mitjana d'autoubicació ideològica (0-10) per grups d'edat al REO 1169 i digues si les diferències són significatives." |

No cal que sapigueu els noms de les variables: l'assistent els buscarà.

### Els números REO

Cada estudi té un número REO únic. Les eines l'accepten en diverses formes: `1169`, `"1169"`, `"REO1169"` o `"REO 1169"`. El número apareix a la fitxa de cada estudi al [portal de dades obertes](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e) i a la web del CEO.

A les eines de microdades, en lloc d'un número REO també es pot posar l'identificador d'un fitxer acumulat, com ara `"bop_presencial"`.

---

## 6. Les eines del servidor Python

Per a cada eina s'indica què fa, els paràmetres principals i un exemple real. Els resultats s'han escurçat on és indicat amb `...`.

### 6.1 `ceo_search_studies`: cercar estudis

| Paràmetre | Què fa |
|---|---|
| `query` | Cerca de text lliure en tots els camps (`"habitatge"`, `"independència"`, `"BOP 2025"`). |
| `collection` | Col·lecció del CEO: Baròmetres, Òmnibus, Sociopolítics, Informes, Valoracions del Govern, Debats, Valors, Metodològic, Longitudinals o Resta d'estudis de la Generalitat. No distingeix accents ni majúscules; `"bop"` equival a Baròmetres i `"resta"` a la darrera. |
| `descriptor` | Àrea temàtica (`"Política"`, `"Salut"`, `"Educació"`). |
| `year_from`, `year_to` | Anys del treball de camp, tots dos inclosos. |
| `methodology` | `quantitativa`, `qualitativa` o `mixta`. |
| `has_microdata` | `true` per obtenir només estudis amb microdades descarregables. |
| `ceo_own_only` | `true` per excloure els estudis d'altres departaments de la Generalitat. |
| `promoter` | Part del nom del departament o unitat promotora. |
| `order` | `newest` (per defecte) o `oldest`, segons la data d'alta al registre. |
| `limit`, `offset` | Nombre de resultats (fins a 100) i paginació. |

**Exemple.** *"Quins baròmetres d'opinió política s'han fet des del 2025?"*

```json
{"collection": "bop", "year_from": 2025, "limit": 4}
```

```json
{
  "total_matches": 5,
  "returned": 4,
  "studies": [
    {"reo": "1169", "title": "Baròmetre d'Opinió Política. 2a onada 2026",
     "fieldwork_start": "2026-09-01", "fieldwork_end": "2026-10-05",
     "collection_mode": "presencial", "sample_size": 2000, "has_microdata": true},
    {"reo": "1167", "title": "Baròmetre d'Opinió Política. 1a onada 2026", ...},
    {"reo": "1145", "title": "Baròmetre d'Opinió Política. 3a onada 2025", ...},
    {"reo": "1126", "title": "Baròmetre d'Opinió Política. 2a onada 2025", ...}
  ],
  "next_offset": 4
}
```

`total_matches` indica que hi ha 5 estudis i només se n'han retornat 4. Per veure la resta, es repeteix la crida amb `"offset": 4`.

**Exemple.** *"Hi ha alguna enquesta del CEO sobre habitatge amb microdades?"*

```json
{"query": "habitatge", "has_microdata": true, "ceo_own_only": true}
```

```json
{
  "total_matches": 1,
  "studies": [
    {"reo": "1125",
     "title": "Enquesta sobre actituds i preferències envers l'habitatge a Catalunya. 2025",
     "collection": "Sociopolítics", "collection_mode": "autoadministrada",
     "sample_size": 3274, "has_microdata": true, ...}
  ]
}
```

### 6.2 `ceo_get_study`: fitxa completa d'un estudi

Retorna tota la informació del registre per a un o més estudis (fins a 20): treball de camp, univers, mostra, error mostral, cost, objectius i els enllaços a tots els documents i fitxers de microdades.

**Exemple.** *"Dona'm la fitxa del REO 1169."*

```json
{"reos": ["1169"]}
```

```json
{
  "studies": [{
    "reo": "1169",
    "title": "Baròmetre d'Opinió Política. 2a onada 2026",
    "collection": "Baròmetres",
    "collection_mode": "presencial",
    "fieldwork": "1 de setembre a 5 d'octubre de 2026",
    "universe": "Població amb ciutadania espanyola de 18 anys i més resident a Catalunya",
    "sample_size_quantitative": 2000,
    "sampling_error": "Es pot aproximar al +/-2,19",
    "cost": 65600,
    "documents": {
      "fitxa_tecnica": "https://documents.dadesobertes.gencat.cat/ceo/docs/REO1169_fitxa_tecnica.pdf",
      "questionari_1": ".../REO1169_questionari.pdf",
      "questionari_2": ".../REO1169_cuestionario.pdf",
      "informe_resultats_1": ".../REO1169_dossier_de_premsa.pdf",
      "taules_estadistiques_1": ".../REO1169_taules_estadistiques.pdf",
      "taules_estadistiques_2": ".../REO1169_taules_estadistiques.xls"
    },
    "microdata": [
      {"field": "microdades_1", "url": ".../REO1169_microdades_anonimitzades.sav", "format": "sav"},
      {"field": "microdades_2", "url": ".../REO1169_microdades_anonimitzades.csv", "format": "csv"}
    ]
  }]
}
```

Els noms de la llista `documents` (`fitxa_tecnica`, `questionari_1`, etc.) són els que s'han de fer servir a `ceo_read_document`. En aquest cas, `questionari_1` és el qüestionari en català i `questionari_2` en castellà.

### 6.3 `ceo_read_document`: llegir un document

| Paràmetre | Què fa |
|---|---|
| `reo` | Número de l'estudi. |
| `document` | Quin document (per defecte `questionari_1`). Accepta també `questionari` i `informe`. |
| `search` | Si s'indica, retorna fragments del text al voltant de cada coincidència, amb el número de pàgina. La cerca no distingeix accents ni majúscules. |
| `start_page` | Primera pàgina que es llegeix. |
| `max_chars` | Màxim aproximat de caràcters retornats (entre 1.000 i 40.000; per defecte 12.000). |

**Exemple de cerca.** *"Com es pregunta la independència al qüestionari del REO 1169?"*

```json
{"reo": "1169", "search": "Estat independent"}
```

```json
{
  "document": "questionari_1",
  "pages_total": 37,
  "hits": [{
    "page": 15,
    "snippet": "1. Una regió d'Espanya\n2. Una comunitat autònoma d'Espanya\n3. Un Estat dins una Espanya federal\n4. Un Estat independent\n98. No ho sap (No llegiu)\n99. No contesta (No llegiu)\n36. I, més concretament, vol que Catalunya esdevingui un Estat independent?\n(Indicador: ACTITUD_INDEPENDENCIA)\nLlegiu opcions de resposta – Només ..."
  }]
}
```

El qüestionari del CEO indica el nom de la variable (`Indicador: ACTITUD_INDEPENDENCIA`). Això fa molt més fàcil trobar-la als microdades.

**Exemple de lectura.** *"Llegeix la fitxa tècnica del REO 1169."*

```json
{"reo": "1169", "document": "fitxa_tecnica", "max_chars": 2500}
```

El resultat inclou el text (`"text"`), les pàgines retornades (`"pages_returned": [1, 2]`) i, si el document continua, la pàgina on cal reprendre la lectura (`"next_start_page": 3`). En aquest cas, la fitxa tècnica explica el disseny mostral: mostra aleatòria estratificada de seccions censals en 6 estrats, rutes aleatòries per als habitatges i quotes per als individus.

### 6.4 `ceo_list_variables`: buscar variables

Llista o cerca les variables dels microdades d'un o més estudis (fins a 10). La primera crida sobre un estudi en descarrega el fitxer.

| Paràmetre | Què fa |
|---|---|
| `reos` | Números REO. |
| `search` | Paraules que han d'aparèixer **totes** al nom o a l'etiqueta de la variable. No distingeix accents ni majúscules. |
| `include_value_labels` | `true` per buscar també dins les etiquetes dels valors. |
| `file_index` | Quin fitxer fer servir si n'hi ha diversos (vegeu l'[apartat 11](#11-resolució-de-problemes)). |
| `limit` | Màxim de variables per estudi (per defecte 200). |

El resultat indica també la variable de ponderació detectada i, si n'hi ha, les variables de disseny mostral (`design_variables`), que el servidor R fa servir automàticament.

**Exemple.** *"Quines variables d'ideologia esquerra-dreta hi ha al REO 1169?"*

```json
{"reos": ["1169"], "search": "esquerra dreta"}
```

```json
{
  "studies": [{
    "reo": "1169",
    "n_rows": 2000,
    "n_variables": 320,
    "detected_weight": "PONDERA",
    "design_variables": {"cluster": ["SECCIO_TEORICA", "ID_RUTA"], "strata": ["CLUSTER_24"]},
    "matches": 11,
    "variables": [
      {"name": "IDEOL_0_10", "label": "28. Quan es parla de política, normalment s'utilitzen les expressions esquerra i dreta, indiqui on s'ubicaria vostè?", "n_value_labels": 4},
      {"name": "IDEOL_PP_0_10", "label": "29a. ... indiqui on ubicaria vostè. PP", "n_value_labels": 13},
      {"name": "IDEOL_ERC_0_10", "label": "29b. ... ERC", "n_value_labels": 13},
      ...
      {"name": "IDEOL_PARE_0_10", "label": "30. ... indiqui on ubicaria al seu pare?", "n_value_labels": 14},
      {"name": "IDEOL_MARE_0_10", "label": "31. ... indiqui on ubicaria a la seva mare?", "n_value_labels": 14}
    ]
  }]
}
```

Una cerca amb `"ideologia"` no hauria trobat res, perquè cap etiqueta conté aquesta paraula. Si una cerca no dona resultats, proveu amb termes que apareguin a la redacció de la pregunta.

**Exemple amb diverses onades.** *"Com es diu la variable d'independència als tres darrers baròmetres?"*

```json
{"reos": ["1145", "1167", "1169"], "search": "estat independent"}
```

| REO | Variable | Etiqueta |
|---|---|---|
| 1145 | `ACTITUD_INDEPENDENCIA` | 39. Vol que Catalunya esdevingui un Estat independent? |
| 1167 | `ACTITUD_INDEPENDENCIA` | 32. Vol que Catalunya esdevingui un Estat independent? |
| 1169 | `ACTITUD_INDEPENDENCIA` | 36. Vol que Catalunya esdevingui un Estat independent? |
| 1169 | `RELACIONS_CAT_ESP` | 35. Creu que Catalunya hauria de ser una regió d'Espanya, una comunitat autònoma d'Espanya, un Estat dins una Espanya federal o un Estat independent? |

El nom de la variable es manté, però el número de pregunta canvia a cada onada. Al REO 1169 la cerca també troba `RELACIONS_CAT_ESP`, perquè la seva etiqueta inclou les paraules "Estat independent". Als altres dos estudis l'etiqueta d'aquesta pregunta deu tenir una redacció diferent, i per això no apareix.

### 6.5 `ceo_describe_variables`: codis i etiquetes

Mostra, per a cada variable, l'etiqueta, el nivell de mesura, les etiquetes dels valors i els valors perduts declarats. Les categories marcades amb `"dk_na": true` són de tipus "no ho sap" o "no contesta". Per a variables numèriques sense etiquetes, mostra el rang i el nombre de valors diferents. Si un nom no existeix, el resultat el posa a `not_found` i suggereix noms semblants a `similar_names`.

**Exemple.** *"Quins codis té ACTITUD_INDEPENDENCIA i com és el pes al REO 1169?"*

```json
{"reo": "1169", "variables": ["ACTITUD_INDEPENDENCIA", "IDEOL_0_10", "PONDERA"]}
```

```json
{
  "variables": [
    {"name": "ACTITUD_INDEPENDENCIA", "measure": "nominal",
     "value_labels": [
       {"code": 1, "label": "Sí", "dk_na": false},
       {"code": 2, "label": "No", "dk_na": false},
       {"code": 98, "label": "No ho sap", "dk_na": true},
       {"code": 99, "label": "No contesta", "dk_na": true}
     ]},
    {"name": "IDEOL_0_10", "measure": "ordinal",
     "value_labels": [
       {"code": 0, "label": "Extrema esquerra", "dk_na": false},
       {"code": 10, "label": "Extrema dreta", "dk_na": false},
       {"code": 98, "label": "No ho sap", "dk_na": true},
       {"code": 99, "label": "No contesta", "dk_na": true}
     ]},
    {"name": "PONDERA", "label": "Coeficients de ponderació", "measure": "scale",
     "range": [1, 1], "n_distinct": 1}
  ]
}
```

Dues coses importants d'aquest resultat:

* A `IDEOL_0_10` només tenen etiqueta els extrems de l'escala (0 i 10) i els codis 98 i 99. Els valors de l'1 al 9 també existeixen, però no tenen etiqueta. Si calculeu una mitjana, cal treure el 98 i el 99, o la mitjana quedarà disparada cap amunt.
* `PONDERA` val 1 per a tots els casos en aquest estudi. Per tant, els resultats ponderats i sense ponderar coincideixen. Vegeu l'[apartat 9.1](#91-ponderació).

### 6.6 `ceo_frequencies`: distribució de freqüències

| Paràmetre | Què fa |
|---|---|
| `reo`, `variable` | Estudi i variable. |
| `weight` | `"auto"` (per defecte) busca la variable de ponderació; `"none"` calcula sense ponderar; o el nom d'una variable concreta. |
| `filters` | Manté només els casos amb aquests codis. Per exemple, `{"SEXE": [2], "EDAT_GR": [1, 2]}`. |
| `drop_dk_na` | `true` per excloure les categories "no ho sap" / "no contesta". Per defecte `false`. |
| `exclude_codes` | Altres codis a excloure, per variable. Per exemple, `{"ACTITUD_INDEPENDENCIA": [98, 99]}`. |
| `keep_declared_missing` | `true` per mantenir els valors declarats perduts al fitxer SPSS. |
| `file_index` | Fitxer de microdades, si n'hi ha diversos. |

Aquests paràmetres funcionen igual a `ceo_crosstab` i `ceo_summarize`.

**Exemple.** *"Quin percentatge vol la independència al REO 1169?"*

```json
{"reo": "1169", "variable": "ACTITUD_INDEPENDENCIA"}
```

| Codi | Resposta | % | n |
|---|---|---|---|
| 1 | Sí | 43,45 | 869 |
| 2 | No | 50,05 | 1.001 |
| 98 | No ho sap | 4,70 | 94 |
| 99 | No contesta | 1,80 | 36 |

Base: 2.000 entrevistes. Pes: `PONDERA`.

**El mateix sense NS/NC.**

```json
{"reo": "1169", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true}
```

| Codi | Resposta | % | n |
|---|---|---|---|
| 1 | Sí | 46,47 | 869 |
| 2 | No | 53,53 | 1.001 |

El bloc `method` del resultat documenta l'exclusió:

```json
"method": {
  "reo": "1169",
  "weight": "PONDERA",
  "rows_in_file": 2000,
  "excluded": [{
    "variable": "ACTITUD_INDEPENDENCIA",
    "reason": "don't know / no answer",
    "codes": [98, 99],
    "labels": ["No ho sap", "No contesta"],
    "n": 130
  }],
  "dk_na_dropped": true,
  "base_unweighted": 1870,
  "base_weighted": 1870.0
}
```

Les dues xifres són correctes, però responen preguntes diferents. La primera és el percentatge sobre el total de la població; la segona, sobre els que tenen opinió. Quan doneu una xifra, digueu quina és.

### 6.7 `ceo_crosstab`: taula creuada

Creua dues variables i retorna percentatges ponderats, recomptes amb i sense ponderar, les bases de cada columna, i la prova de khi quadrat amb la V de Cramér.

| Paràmetre | Què fa |
|---|---|
| `row`, `column` | Variable de files i variable de columnes. |
| `percent` | `column` (per defecte), `row`, `total` o `none`. |

Amb `column`, cada columna suma 100: és el que cal per comparar grups. Poseu la variable que defineix els grups a les columnes.

**Exemple.** *"Varia el suport a la independència segons l'edat al REO 1169?"*

```json
{"reo": "1169", "row": "ACTITUD_INDEPENDENCIA", "column": "EDAT_GR"}
```

| | 18-24 | 25-34 | 35-49 | 50-64 | Més de 64 |
|---|---|---|---|---|---|
| Sí | 40,6 | 36,9 | 41,1 | 45,8 | 46,9 |
| No | 50,8 | 54,7 | 51,2 | 48,9 | 48,0 |
| No ho sap | 6,4 | 6,4 | 6,1 | 3,7 | 3,3 |
| No contesta | 2,1 | 2,1 | 1,7 | 1,6 | 1,8 |
| **Base (n)** | 187 | 236 | 479 | 548 | 550 |

```json
"association": {
  "chi2": 15.711, "df": 12, "p_value": 0.2049, "cramers_v": 0.0512,
  "note": "Weights normalised to the unweighted n; not a design-based test."
}
```

Els grups de més edat diuen "Sí" una mica més sovint, però la prova de khi quadrat no permet afirmar que hi hagi associació (p = 0,20), i la V de Cramér és molt baixa (0,05). Les bases dels grups joves són petites (187 i 236 casos). A l'[apartat 7.2](#72-ceo_svy_crosstab-taula-creuada-amb-intervals) hi ha la mateixa taula amb intervals de confiança.

**Exemple amb filtre.** *"Entre els menors de 35 anys, hi ha diferències per sexe? Sense NS/NC."*

```json
{
  "reo": "1169",
  "row": "ACTITUD_INDEPENDENCIA",
  "column": "SEXE",
  "drop_dk_na": true,
  "filters": {"EDAT_GR": [1, 2]}
}
```

| | Masculí | Femení |
|---|---|---|
| Sí | 42,5 | 41,7 |
| No | 57,5 | 58,3 |
| **Base (n)** | 200 | 187 |

El bloc `method` recull el filtre i les exclusions:

```json
"filters": [{"variable": "EDAT_GR", "keep_codes": [1, 2], "labels": ["De 18 a 24 anys", "De 25 a 34 anys"]}],
"rows_after_filters": 423,
"excluded": [{"variable": "ACTITUD_INDEPENDENCIA", "reason": "don't know / no answer", "codes": [98, 99], "n": 36}],
"base_unweighted": 387
```

És a dir: dels 2.000 casos, 423 tenen entre 18 i 34 anys; d'aquests, se n'exclouen 36 que no saben o no contesten, i la taula es fa amb els 387 restants. No hi ha diferència entre homes i dones (p = 0,88).

### 6.8 `ceo_summarize`: mitjanes

Calcula la mitjana, la desviació típica i un error típic aproximat d'una variable numèrica (per exemple, una escala de 0 a 10), en total o per grups.

| Paràmetre | Què fa |
|---|---|
| `variable` | Variable numèrica. |
| `by` | Variable de grups (opcional). |
| `drop_dk_na` | Aquí és `true` per defecte, a diferència de les altres eines. |

**Exemple.** *"Quina és la mitjana d'autoubicació ideològica per edat al REO 1169?"*

```json
{"reo": "1169", "variable": "IDEOL_0_10", "by": "EDAT_GR"}
```

| Grup | Mitjana | DT | ET aprox. | n |
|---|---|---|---|---|
| **Total** | **4,27** | 1,92 | 0,04 | 1.900 |
| 18-24 | 4,39 | 2,07 | 0,16 | 178 |
| 25-34 | 4,34 | 2,17 | 0,15 | 223 |
| 35-49 | 4,30 | 2,09 | 0,10 | 463 |
| 50-64 | 4,23 | 1,82 | 0,08 | 519 |
| Més de 64 | 4,21 | 1,67 | 0,07 | 517 |

Escala de 0 (extrema esquerra) a 10 (extrema dreta). S'han exclòs 100 casos que no saben o no contesten (codis 98 i 99).

Les mitjanes són gairebé iguals en tots els grups. El servidor R ho confirma amb una prova formal (vegeu l'[apartat 7.3](#73-ceo_svy_mean-mitjanes-amb-intervals-i-prova-de-diferències)).

El resultat inclou sempre un avís quan la variable té etiquetes de valor: recorda que cal comprovar que els codis de tipus "no ho sap" s'han exclòs abans d'interpretar la mitjana. Aquí ja s'han exclòs; ho confirma el bloc `method`.

### 6.9 `ceo_loaded_datasets`: fitxers carregats

Mostra els fitxers de microdades que hi ha a la memòria en aquest moment, quantes columnes se n'han llegit i la carpeta de la memòria cau. Per defecte el servidor en manté 4 alhora; quan se n'obre un cinquè, descarta el que fa més temps que no s'ha fet servir (es torna a carregar des del disc sense descarregar-lo).

### 6.10 `ceo_list_merged_datasets`: les microdades acumulades

Llista els fitxers acumulats del CEO, amb l'identificador que cal fer servir a les altres eines:

| Identificador | Fitxer |
|---|---|
| `bop_presencial` | Baròmetre d'Opinió Política, onades presencials des del 2014 |
| `bop_telefonica` | Baròmetre d'Opinió Política, onades telefòniques del 2006 al 2013 |
| `context` | Enquestes de context |
| `vdg_telefonica`, `vdg_presencial`, `vdg_autoadministrada` | Valoració del Govern, segons el mètode de recollida |
| `debats` | Debats |
| `longitudinal` | Enquesta longitudinal |

L'identificador substitueix el número REO a `ceo_list_variables`, `ceo_describe_variables`, `ceo_frequencies`, `ceo_crosstab`, `ceo_summarize`, `ceo_trend` i a totes les eines del servidor R. Cada entrevista conserva el número REO de la seva onada a la variable `REO`, de manera que es pot filtrar una onada (`"filters": {"REO": [1169]}`) o un any (`"filters": {"ANY": [2025]}`).

Coses a saber:

* **Mida.** El fitxer dels Baròmetres presencials té 61.838 entrevistes de 34 onades i 1.560 variables, i fa uns 250 MB. Els servidors no el carreguen sencer: llegeixen els noms i les etiquetes de la capçalera, i de les dades només les columnes que necessita cada anàlisi (uns segons la primera vegada; després, a l'instant).
* **Variables buides.** Moltes preguntes només es van fer en algunes onades. Al fitxer dels Baròmetres, el 80 % de les cel·les són buides.
* **Actualitzacions.** El CEO afegeix les onades noves a aquests fitxers. Els servidors comproven un cop al dia si n'hi ha una versió nova i, si n'hi ha, la tornen a descarregar.
* **Documentació.** No tenen qüestionari propi: cal llegir el de cada onada, amb `ceo_read_document` i el número REO de l'onada. Les guies d'ús dels fitxers acumulats de Valoració del Govern i de l'enquesta longitudinal que enllaça la web del CEO no estaven disponibles quan es va escriure aquesta guia.

### 6.11 `ceo_trend`: una pregunta onada a onada

Calcula la distribució ponderada d'una variable a cada onada d'un fitxer acumulat. Per a cada onada dona el número REO, el número de baròmetre, l'any i el mes, la base i els percentatges. Les onades del fitxer en què no es va fer la pregunta apareixen a part, a `waves_without_data`.

Accepta els mateixos paràmetres que `ceo_frequencies`, i `wave` si les onades s'identifiquen amb una variable diferent de `REO`.

**Exemple.** *"Com ha evolucionat el suport a la independència als Baròmetres presencials, sense NS/NC?"*

```json
{"reo": "bop_presencial", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true}
```

```json
{
  "categories": [{"code": 1, "label": "Sí"}, {"code": 2, "label": "No"}],
  "waves": [
    {"wave": 774, "bop_num": 34, "any": 2015, "mes": 2, "n_unweighted": 1832, "n_weighted": 1843.05, "percent": [47.91, 52.09]},
    {"wave": 795, "bop_num": 35, "any": 2015, "mes": 6, "n_unweighted": 1841, "n_weighted": 1857.83, "percent": [46.21, 53.79]},
    ...
    {"wave": 1169, "bop_num": 65, "any": 2026, "mes": 9, "n_unweighted": 1870, "n_weighted": 1870.0, "percent": [46.47, 53.53]}
  ],
  "waves_without_data": [746, 758]
}
```

Resum de la sèrie (% de "Sí" sobre els que tenen opinió):

| Període | Onades | % Sí |
|---|---|---|
| 2015 | 774, 795, 804 | 47,9 · 46,2 · 49,4 |
| 2016 | 816, 826, 835 | 49,9 · 52,9 · 49,9 |
| 2017 | 850, 857, 863 | 47,7 · 45,4 · 52,8 |
| 2018 | 885, 901, 908 | 52,4 · 51,0 · 52,3 |
| 2019 | 919, 942, 954 | 52,3 · 47,7 · 47,7 |
| 2020 | 962, 974, 985 | 48,8 · 45,5 · 47,1 |
| 2022 | 1019, 1031, 1035 | 47,9 · 43,9 · 45,3 |
| 2023 | 1050, 1061, 1071 | 45,9 · 44,4 · 44,0 |
| 2024 | 1082, 1101, 1112 | 44,9 · 42,8 · 42,3 |
| 2025 | 1119, 1126, 1145 | 41,0 · 43,8 · 42,8 |
| 2026 | 1167, 1169 | 47,1 · 46,5 |

Les dues primeres onades presencials (2014, REO 746 i 758) no tenen aquesta pregunta. Els percentatges de les tres darreres onades coincideixen exactament amb els que s'obtenen dels fitxers de cada estudi (vegeu l'[apartat 8.1](#81-evolució-duna-pregunta-entre-onades)).

---

## 7. Les eines del servidor R

El servidor R té quatre eines, equivalents a les eines d'anàlisi del servidor Python. Seleccionen els casos amb les mateixes regles, de manera que els percentatges, les mitjanes i les bases coincideixen. El que hi afegeixen és la part inferencial:

* **error típic** de cada percentatge o mitjana;
* **interval de confiança** (per defecte al 95 %); per als percentatges, un interval logit, que no surt mai de l'interval 0-100;
* **efecte de disseny** (`deff`): quant augmenta la variància respecte d'una mostra aleatòria simple amb el mateix nombre de casos;
* **proves basades en el disseny**: Rao-Scott per a les taules creuades i una prova de Wald per comparar mitjanes entre grups;
* **disseny mostral real** quan el fitxer el recull (vegeu l'[apartat 9.3](#93-disseny-mostral-i-inferència)).

### Paràmetres

Els mateixos que al servidor Python, amb aquestes diferències:

| Paràmetre | Què fa |
|---|---|
| `filters`, `exclude_codes` | S'escriuen com a text: `"EDAT_GR=1,2; SEXE=2"` o `"P29=98,99"`. Variables separades per punt i coma; codis, per comes. |
| `cluster`, `strata` | Variables de conglomerat (unitat primària de mostreig) i d'estrat. Per defecte, `"auto"`: el servidor fa servir les variables de disseny dels Baròmetres si totes les entrevistes analitzades en tenen. `"none"` les ignora; també s'hi pot posar el nom d'una variable. |
| `conf_level` | Nivell de confiança dels intervals (per defecte 0,95). |

El bloc `method` diu sempre quin disseny s'ha fet servir, per exemple:

```json
"design": "clusters: SECCIO_TEORICA; strata: CLUSTER_24",
"variance": "Taylor linearisation (R survey 4.4.2)",
"confidence_level": 0.95
```

o bé, si el fitxer no té variables de disseny:

```json
"design": "weights only, treated as weighted simple random sampling"
```

### 7.1 `ceo_svy_frequencies`: percentatges amb intervals

**Exemple.** *"Quin percentatge vol la independència al REO 1169, sense NS/NC, amb l'interval de confiança?"*

```json
{"reo": "1169", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true}
```

```json
"rows": [
  {"code": 1, "label": "Sí", "percent": 46.47, "se": 1.2, "ci_low": 44.11, "ci_high": 48.85,
   "deff": 1.084, "n_unweighted": 869, "n_weighted": 869},
  {"code": 2, "label": "No", "percent": 53.53, "se": 1.2, "ci_low": 51.15, "ci_high": 55.89,
   "deff": 1.084, "n_unweighted": 1001, "n_weighted": 1001}
]
```

| Resposta | % | Error típic | IC 95 % | n |
|---|---|---|---|---|
| Sí | 46,5 | 1,20 | 44,1 – 48,9 | 869 |
| No | 53,5 | 1,20 | 51,2 – 55,9 | 1.001 |

Els percentatges i la base (1.870) són els mateixos que dona `ceo_frequencies`. El servidor ha fet servir les seccions censals com a conglomerats i els grups de seccions com a estrats (`"design": "clusters: SECCIO_TEORICA; strata: CLUSTER_24"`). L'efecte de disseny és 1,08: l'error és un 4 % més gran que el d'una mostra aleatòria simple.

Com canvia l'error segons el disseny que es tingui en compte:

| Disseny | Error típic | IC 95 % | Efecte de disseny |
|---|---|---|---|
| Només pesos (`"cluster": "none", "strata": "none"`) | 1,15 | 44,2 – 48,7 | 1,00 |
| Només conglomerats (`"strata": "none"`) | 1,68 | 43,2 – 49,8 | 2,12 |
| Conglomerats i estrats (per defecte) | 1,20 | 44,1 – 48,9 | 1,08 |

Les respostes s'assemblen dins de cada secció censal, cosa que per si sola doblaria la variància. Però els estrats agrupen seccions de comportament polític semblant, i això compensa gairebé tot l'efecte. Per això cal fer servir conglomerats i estrats alhora: només conglomerats exageraria l'error.

### 7.2 `ceo_svy_crosstab`: taula creuada amb intervals

**Exemple.** *"Varia el suport a la independència segons l'edat al REO 1169? Dona'm els intervals de confiança."*

```json
{"reo": "1169", "row": "ACTITUD_INDEPENDENCIA", "column": "EDAT_GR"}
```

Fila "Sí" (percentatges per columna):

| Edat | % Sí | Error típic | IC 95 % | n |
|---|---|---|---|---|
| 18-24 | 40,6 | 3,21 | 34,5 – 47,1 | 187 |
| 25-34 | 36,9 | 3,34 | 30,5 – 43,7 | 236 |
| 35-49 | 41,1 | 2,11 | 37,0 – 45,4 | 479 |
| 50-64 | 45,8 | 2,14 | 41,6 – 50,1 | 548 |
| Més de 64 | 46,9 | 2,24 | 42,5 – 51,4 | 550 |

```json
"association": {
  "rao_scott_f": 1.327, "df_num": 11.09, "df_den": 1708.37, "p_value": 0.2023, "cramers_v": 0.0512,
  "note": "Rao-Scott second-order correction; Cramer's V from weights normalised to the unweighted n."
}
```

Els intervals mostren per què no es pot parlar de diferències per edat: se solapen tots. La prova de Rao-Scott, que té en compte el disseny, dona p = 0,20, pràcticament igual que la prova aproximada del servidor Python.

Amb `"percent": "row"` cada fila suma 100, i amb `"percent": "total"` sumen 100 totes les cel·les.

### 7.3 `ceo_svy_mean`: mitjanes amb intervals i prova de diferències

**Exemple.** *"La mitjana d'autoubicació ideològica és diferent entre homes i dones al REO 1169?"*

```json
{"reo": "1169", "variable": "IDEOL_0_10", "by": "SEXE"}
```

| Grup | Mitjana | Error típic | IC 95 % | n |
|---|---|---|---|---|
| **Total** | **4,27** | 0,046 | 4,18 – 4,36 | 1.900 |
| Masculí | 4,33 | 0,065 | 4,20 – 4,46 | 930 |
| Femení | 4,21 | 0,063 | 4,09 – 4,34 | 970 |

```json
"equal_means_test": {
  "f": 1.781, "df_num": 1, "df_den": 153, "p_value": 0.184,
  "note": "Design-based Wald test that all group means are equal."
}
```

Els homes s'ubiquen una dècima més a la dreta, però la diferència no és significativa (p = 0,18). Amb `"by": "EDAT_GR"` la prova dona p = 0,76: tampoc no hi ha diferències per edat. Els graus de llibertat del denominador (153) depenen del nombre de seccions i estrats, no del nombre d'entrevistes.

Com a `ceo_summarize`, els codis "no ho sap" i "no contesta" s'exclouen per defecte (aquí, 100 casos).

### 7.4 `ceo_svy_trend`: sèries d'onades amb intervals

Fa el mateix que `ceo_trend`, però amb l'interval de confiança de cada percentatge. Cada onada és una mostra independent i s'estima amb el seu propi disseny, que s'indica onada per onada.

**Exemple.** *"Evolució del suport a la independència als Baròmetres presencials, amb intervals de confiança."*

```json
{"reo": "bop_presencial", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true}
```

Algunes onades del resultat:

| Onada (REO) | Data | % Sí | IC 95 % | n | Disseny |
|---|---|---|---|---|---|
| 774 | 2/2015 | 47,9 | 45,1 – 50,7 | 1.832 | només pesos |
| 919 | 3/2019 | 52,3 | 48,7 – 56,0 | 1.387 | conglomerats |
| 1019 | 3/2022 | 47,9 | 45,6 – 50,2 | 1.828 | conglomerats i estrats |
| 1119 | 2/2025 | 41,0 | 38,3 – 43,8 | 1.835 | conglomerats i estrats |
| 1169 | 9/2026 | 46,5 | 44,1 – 48,9 | 1.870 | conglomerats i estrats |

El disseny disponible canvia al llarg de la sèrie (vegeu l'[apartat 9.3](#93-disseny-mostral-i-inferència)), i per això els intervals d'onades de mida semblant tenen amplades diferents. Els de 2019 i 2020 són els més amples, perquè aquelles onades tenen conglomerats però no estrats.

La sèrie completa triga uns 15 segons, perquè estima 32 onades per separat.

### 7.5 Fer servir les funcions directament des d'R

Les funcions del paquet també es poden cridar des d'R, sense cap assistent:

```r
library(ceostats)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_crosstab(ds, "ACTITUD_INDEPENDENCIA", "SEXE", drop_dk_na = TRUE, filters = "EDAT_GR=1,2")
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")

bop <- load_study("bop_presencial")
svy_trend(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_frequencies(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE, filters = "ANY=2025")
```

Les columnes llegides es guarden a `ds$loaded`, amb les etiquetes de variables i valors de `haven`, i les podeu analitzar amb qualsevol altre paquet d'R. Per llegir-ne més: `ceostats:::ds_frame(ds, c("VAR1", "VAR2"))`.

---

## 8. Exemples complets

### 8.1 Evolució d'una pregunta entre onades

**Pregunta:** *"Ha canviat el suport a la independència entre les darreres onades del Baròmetre, sense comptar els que no saben o no contesten?"*

Hi ha dues maneres de fer-ho:

* **Amb el fitxer acumulat** (recomanat): una sola crida a `ceo_trend` o `ceo_svy_trend` amb `"reo": "bop_presencial"` dona totes les onades (vegeu els apartats [6.11](#611-ceo_trend-una-pregunta-onada-a-onada) i [7.4](#74-ceo_svy_trend-sèries-donades-amb-intervals)).
* **Amb els fitxers de cada estudi**: `ceo_list_variables` amb `{"reos": ["1145", "1167", "1169"], "search": "estat independent"}` per comprovar que la variable existeix a tots tres, i després una freqüència per estudi.

Les dues vies donen exactament els mateixos percentatges. Les tres darreres onades, amb `ceo_svy_trend`:

| Onada | REO | Treball de camp | % Sí | IC 95 % | Base (n) |
|---|---|---|---|---|---|
| 3a onada 2025 | 1145 | 13/10 – 11/11/2025 | 42,8 | 40,2 – 45,3 | 1.841 |
| 1a onada 2026 | 1167 | 21/05 – 25/05/2026 | 47,1 | 44,8 – 49,4 | 1.911 |
| 2a onada 2026 | 1169 | 01/09 – 05/10/2026 | 46,5 | 44,1 – 48,9 | 1.870 |

Abans de comparar onades, cal comprovar al qüestionari de cada estudi que la pregunta i les opcions de resposta són les mateixes. Aquí el nom de la variable es manté, però el número de pregunta canvia (39, 32 i 36): la pregunta ocupa un lloc diferent al qüestionari, i les preguntes prèvies poden ser diferents.

Per saber si un canvi és més gran que l'error mostral: els intervals donen un error típic d'uns 1,2-1,3 punts per onada, de manera que l'error típic de la diferència entre dues onades independents és d'uns 1,8 punts, i el marge al 95 %, d'uns ±3,5 punts. La pujada entre la 3a onada de 2025 i la 1a de 2026 (4,3 punts) el supera; la diferència entre les dues onades de 2026 (0,6 punts) no. Que dos intervals se solapin una mica, com aquí els de 2025 i la 1a onada de 2026, no vol dir que la diferència no sigui significativa.

Per tenir més precisió en un període, es poden ajuntar onades. Tot el 2025 junt (tres onades):

```json
{"reo": "bop_presencial", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true, "filters": "ANY=2025"}
```

dona un 42,5 % de "Sí" (IC 95 %: 41,0 – 44,0), amb conglomerats i estrats definits dins de cada onada.

### 8.2 Del qüestionari a la taula

**Pregunta:** *"Al darrer baròmetre, com valoren Salvador Illa per edats?"*

1. `ceo_list_variables` amb `{"reos": ["1169"], "search": "valoracio"}` troba 14 variables de valoració de líders, entre les quals `VAL_S_ILLA_0_10` ("49d. Valoració de l'actuació política de líders polítics: Salvador Illa").
2. `ceo_describe_variables` mostra quins codis són "no ho sap" o "no contesta" i si hi ha codis especials, per exemple per a qui no coneix el líder.
3. `ceo_read_document` amb `{"reo": "1169", "search": "Salvador Illa"}` mostra com es formula la pregunta i com es tracta qui no coneix el líder.
4. `ceo_summarize` o `ceo_svy_mean` amb `"variable": "VAL_S_ILLA_0_10", "by": "EDAT_GR"` dona la mitjana per grups d'edat.

El pas 2 és el que més importa. Si un codi com "no el coneix" no està etiquetat com a NS/NC, el servidor no l'exclourà automàticament i caldrà afegir-lo a `exclude_codes`.

### 8.3 Una submostra territorial

**Pregunta:** *"Quina és la distribució de preferències sobre la relació entre Catalunya i Espanya a la província de Girona?"*

1. `ceo_list_variables` amb `{"reos": ["1169"], "search": "provincia"}` troba `PROVINCIA`.
2. `ceo_describe_variables` amb `{"reo": "1169", "variables": ["PROVINCIA"]}` dona el codi de Girona.
3. `ceo_svy_frequencies` amb `{"reo": "1169", "variable": "RELACIONS_CAT_ESP", "filters": "PROVINCIA=<codi>"}`, o `ceo_frequencies` amb `"filters": {"PROVINCIA": [<codi>]}`.

Amb una mostra total de 2.000 casos, la submostra d'una província petita pot tenir només uns quants centenars de casos. Mireu sempre `base_unweighted` abans d'interpretar el resultat; amb el servidor R, els intervals de confiança ja mostren quanta incertesa hi ha.

### 8.4 Estudis sense microdades

Molts estudis, sobretot els antics i els de la col·lecció "Resta d'estudis de la Generalitat", només tenen documents. Per exemple, l'*Enquesta d'inserció laboral dels titulats i titulades de les universitats catalanes. 2026* (REO 1170) té 24.091 entrevistes, però no té microdades al registre. Si demaneu una anàlisi d'aquest estudi, el servidor respon:

```
BLOCKED: REO 1170 has no microdata in the register. ... Use ceo_read_document instead.
```

En aquests casos, l'assistent pot llegir l'informe de resultats o les taules estadístiques en PDF amb `ceo_read_document`.

---

## 9. Qüestions metodològiques

### 9.1 Ponderació

Amb `weight="auto"`, els servidors busquen una variable de ponderació pel nom (`PONDERA`, `PONDERACIO`, `PES`, `PESO`, `WEIGHT`, etc.) i, si no en troben cap, per l'etiqueta. Només accepten variables numèriques, sense etiquetes de valor i sense valors negatius. Si no en troben cap, calculen sense ponderar, i el bloc `method` ho indica amb `"weight": "none (unweighted)"`.

Podeu forçar una variable concreta (`"weight": "PES_ALTRE"`) o desactivar la ponderació (`"weight": "none"`).

Que el servidor trobi una variable de ponderació no vol dir que la mostra estigui ponderada. Als BOP de 2026, `PONDERA` val 1 per a tothom; els resultats ponderats i sense ponderar són idèntics. Per comprovar-ho en qualsevol estudi, mireu el rang de la variable de pes amb `ceo_describe_variables`, o compareu `base_unweighted` i `base_weighted` al bloc `method`.

### 9.2 "No ho sap", "no contesta" i valors perduts

| Tipus | Exemple | Tractament per defecte |
|---|---|---|
| Valors perduts del sistema | Cel·les buides | S'exclouen sempre. |
| Valors declarats perduts al fitxer SPSS | Codis marcats com a *missing* a SPSS | S'exclouen. Es mantenen amb `keep_declared_missing: true`. |
| Categories "no ho sap" / "no contesta" | Codis 98 i 99 als BOP | Freqüències i taules: **es mantenen**, com a les taules del CEO. Mitjanes: **s'exclouen**. Es controla amb `drop_dk_na`. |

Els servidors reconeixen les categories NS/NC per l'etiqueta ("no ho sap", "no contesta", "NS/NC", "no sabe", "don't know", etc.). `ceo_describe_variables` mostra quines ha reconegut (`"dk_na": true`). Si n'hi ha alguna altra que vulgueu excloure, com ara "no el coneix" o "no aplicable", afegiu-la amb `exclude_codes`.

Tota exclusió queda registrada al bloc `method`, amb el motiu, els codis i el nombre de casos.

### 9.3 Disseny mostral i inferència

Els Baròmetres presencials no són mostres aleatòries simples. Es trien seccions censals dins d'estrats (grups de seccions de comportament polític semblant), es fan rutes aleatòries dins de cada secció i s'apliquen quotes. Les entrevistes d'una mateixa secció s'assemblen entre elles, cosa que augmenta l'error, i els estrats el redueixen.

Els fitxers de microdades recullen aquest disseny en algunes variables:

| Variable | Què és | Onades presencials |
|---|---|---|
| `SECCIO_TEORICA` | Secció censal (unitat primària de mostreig), pseudoanonimitzada | Des del 2019 |
| `ID_RUTA` | Ruta dins de la secció | Des del 2019 |
| `CLUSTER_21` | Estrat (malgrat el nom) | Del 2022 al febrer del 2025 |
| `CLUSTER_24` | Estrat (malgrat el nom) | Des del juny del 2025 |

Les onades de 2014 a 2018 no tenen variables de disseny, i les de 2019 i 2020 tenen seccions però no estrats.

Els dos servidors tracten la inferència de manera diferent:

| | Servidor Python | Servidor R |
|---|---|---|
| Error típic | Només per a mitjanes, amb la mida efectiva de Kish | Per a percentatges, cel·les i mitjanes, per linearització de Taylor |
| Intervals de confiança | No | Sí (logit per als percentatges) |
| Prova a les taules | Khi quadrat amb els pesos reescalats a la n | Rao-Scott (correcció de segon ordre) |
| Comparació de mitjanes | No | Prova de Wald |
| Disseny mostral | L'indica (`design_variables_in_file`), però no el fa servir | El fa servir automàticament si totes les entrevistes analitzades en tenen |

Al servidor R, amb els valors per defecte (`"cluster": "auto"`, `"strata": "auto"`):

* si totes les entrevistes analitzades tenen secció i estrat, es fan servir tots dos;
* si tenen secció però no estrat, només conglomerats (2019-2020);
* si en falta alguna, només pesos, i el bloc `method` ho diu (`"weights only ... (design variables missing for N analysed cases)"`);
* en els fitxers acumulats, els conglomerats i els estrats es defineixen dins de cada onada, perquè cada onada és una mostra independent.

Quan només es poden fer servir els pesos, l'error real és probablement més gran que el que s'obté. Les onades de 2019 i 2020 en donen una idea: amb seccions però sense estrats, l'efecte de disseny és d'aproximadament 2. Interpreteu amb prudència les diferències que just superen el llindar en les onades sense disseny, i en els estudis que no són Baròmetres, que en general no tenen aquestes variables.

### 9.4 Comparabilitat entre estudis

Els noms de les variables, els codis i la redacció de les preguntes poden canviar d'una onada a l'altra. Abans de comparar:

* feu servir `ceo_list_variables` amb tots els estudis alhora per localitzar la variable equivalent a cadascun;
* comproveu amb `ceo_describe_variables` que els codis signifiquen el mateix;
* llegiu la pregunta al qüestionari de cada estudi;
* tingueu en compte canvis de mètode de recollida (presencial, telefònic, en línia), que afecten especialment la proporció de NS/NC.

### 9.5 Cobertura i qualitat de les dades

* Molts estudis antics i la majoria dels de la "Resta d'estudis de la Generalitat" no tenen microdades.
* Alguns microdades només es publiquen en CSV, sense etiquetes; aleshores només es veuen els codis numèrics, i cal llegir el qüestionari per interpretar-los. Els CSV només els llegeix el servidor Python. Els fitxers Excel no es poden llegir.
* Els PDF escanejats no tenen text extraïble; el servidor ho avisa amb un missatge (`"warning": "No extractable text..."`).
* Les metadades del registre poden tenir errors. Per exemple, el REO 1125 té registrat un final del treball de camp el 14/04/2005 i un inici el 13/02/2025: probablement el final és el 2025. Si una data o una mida de mostra sembla estranya, contrasteu-la amb la fitxa tècnica.

---

## 10. Com informar dels resultats

Tot resultat analític inclou un bloc `method`. Quan doneu una xifra, n'heu d'indicar com a mínim:

* l'estudi i el número REO;
* la pregunta (redacció o nom de la variable);
* si s'han exclòs els NS/NC;
* la variable de ponderació;
* la base (n);
* els filtres aplicats, si n'hi ha;
* si doneu un interval, el nivell de confiança i el disseny amb què s'ha calculat (camp `design`);
* si les dades venen d'un fitxer acumulat, quin fitxer i quines onades.

**Exemple de redacció:**

> Segons el Baròmetre d'Opinió Política de la 2a onada de 2026 del CEO (REO 1169, treball de camp de l'1 de setembre al 5 d'octubre de 2026), el 46,5 % de les persones amb opinió vol que Catalunya esdevingui un Estat independent (interval de confiança al 95 %: 44,1 – 48,9 %) i el 53,5 % no ho vol (n = 1.870; s'exclouen les respostes "no ho sap" i "no contesta"; dades ponderades amb PONDERA; l'interval té en compte el disseny mostral, amb les seccions censals com a conglomerats i els estrats de la mostra).

**Font recomanada:**

> Centre d'Estudis d'Opinió. *Baròmetre d'Opinió Política. 2a onada 2026* (REO 1169). Microdades anonimitzades. Registre d'Estudis d'Opinió, Generalitat de Catalunya. Consultat a través de ceo-mcp.

Per a dades de fitxers acumulats:

> Centre d'Estudis d'Opinió. *Baròmetre d'Opinió Política: microdades acumulades, enquestes presencials* (onades REO 1145 a 1169). Generalitat de Catalunya. Versió consultada el desembre de 2026, a través de ceo-mcp.

Com que el CEO actualitza els fitxers acumulats, indiqueu quan els vau consultar.

Podeu demanar a l'assistent que acompanyi cada xifra d'aquesta informació. Ho té indicat a la descripció de les eines, però convé recordar-ho si genereu un informe.

---

## 11. Resolució de problemes

### Missatges `BLOCKED`

Quan una petició no es pot fer, els servidors responen amb un missatge que comença per `BLOCKED` i diu quina eina ho resol. L'assistent normalment ho corregeix sol.

| Missatge | Causa | Solució |
|---|---|---|
| `'xxx' is not a valid REO number or merged dataset` | El número o l'identificador no és vàlid. | Buscar l'estudi amb `ceo_search_studies`, o el fitxer amb `ceo_list_merged_datasets`. |
| `'bop_presencial' is a merged dataset, not a study in the register` | S'ha demanat la fitxa o un document d'un fitxer acumulat. | Fer servir el número REO de l'onada (variable `REO`) per llegir-ne el qüestionari. |
| `REO nnnn is not in the register` | El número no existeix. | Ídem. |
| `REO nnnn has no microdata in the register` | L'estudi només té documents. | Fer servir `ceo_read_document`. |
| `REO nnnn has no document 'xxx'. Available: ...` | El document no existeix. | Triar un dels que llista el missatge. |
| `row variable 'ACTITUD_INDEPENDENSIA' does not exist in REO 1169. Similar names: ACTITUD_INDEPENDENCIA.` | El nom està mal escrit o la variable té un altre nom en aquest estudi. | Fer servir el nom suggerit, o buscar-lo amb `ceo_list_variables`. |
| `file_index must be between 1 and n` | S'ha demanat un fitxer que no existeix. | Consultar els fitxers amb `ceo_get_study`. |
| `Microdata format 'xlsx' is not supported` | Els microdades només són en Excel (o en CSV, al servidor R). | Provar un altre `file_index`, o el servidor Python per als CSV. |
| `Could not read 'xxx'. Use the form "VAR=1,2; OTHER=3".` | Filtre mal escrit al servidor R. | Corregir el format. |
| `No cases remain after filters and exclusions` | Els filtres eliminen tots els casos. | Revisar els codis dels filtres amb `ceo_describe_variables`. |

### Diversos fitxers de microdades

Quan un estudi té diversos fitxers, els servidors trien primer el `.sav` (SPSS), perquè és el que conté les etiquetes. Si voleu un altre fitxer, indiqueu-ne la posició a la llista `microdata` de `ceo_get_study` amb `file_index` (començant per 1). Al REO 1169, `file_index: 2` seria el CSV.

### L'assistent no mostra les eines

* Comproveu que el fitxer de configuració és vàlid (comes, cometes, claus) i que la clau és la que espera el vostre assistent (`mcpServers`, o `servers` a VS Code).
* Comproveu que la ruta de `--directory` és correcta i que hi heu executat `uv sync`.
* Feu servir la ruta completa de `uv` o de `Rscript` si cal. A Windows, `Rscript` sovint no és al `PATH`.
* Reinicieu l'assistent.
* Executeu `uv run ceo-mcp check` des de la carpeta del projecte: si falla, el problema és del servidor o de la connexió, no de l'assistent.

### El servidor R no arrenca o triga

Carregar R i els paquets pot trigar uns segons. A Codex, augmenteu `startup_timeout_sec`. Si no arrenca, executeu `Rscript -e "ceostats::serve()"` en un terminal: si falta algun paquet, R ho dirà.

### La primera consulta és lenta

La primera vegada que s'obre un estudi, el servidor en descarrega els microdades (pocs megabytes per als baròmetres; més per a estudis grans). Les consultes següents fan servir la còpia local. Si l'assistent talla la crida abans que acabi, augmenteu-ne el temps d'espera (vegeu l'[apartat 3](#3-connectar-lassistent)) o carregueu l'estudi abans amb `uv run ceo-mcp check <REO>`.

Amb els fitxers acumulats, la descàrrega és més llarga (uns 250 MB per als Baròmetres presencials) i convé fer-la abans amb `uv run ceo-mcp check bop_presencial`. Un cop descarregat, la primera anàlisi d'una variable triga uns segons perquè el servidor llegeix les seves columnes del fitxer; les següents són immediates. Una sèrie completa amb `ceo_svy_trend` triga uns 15 segons.

### Les dades d'un estudi han canviat

Els fitxers descarregats es guarden indefinidament, perquè els documents publicats no solen canviar. Si el CEO en publica una versió corregida, esborreu la carpeta de la memòria cau (la mostra `ceo_loaded_datasets` o `uv run ceo-mcp check`) i el servidor tornarà a descarregar el fitxer.

---

## 12. Configuració avançada

Totes les opcions són variables d'entorn opcionals.

| Variable | Per defecte | Funció |
|---|---|---|
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | Carpeta on es guarden els fitxers descarregats i el text extret dels PDF. La fan servir tots dos servidors. |
| `CEO_MCP_MAX_DATASETS` | `4` | Nombre de fitxers de microdades que es mantenen a la memòria (cada servidor). |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Mida màxima d'una descàrrega (servidor Python). |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Segons que es guarden a la memòria les consultes al registre (servidor Python). |
| `CEO_MCP_MERGED_REFRESH` | `86400` | Segons entre comprovacions de si hi ha una versió nova d'un fitxer acumulat (per defecte, un dia). |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Temps màxim d'espera de les consultes al registre, en segons (servidor Python). |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Temps màxim d'espera de les descàrregues, en segons. |
| `SOCRATA_APP_TOKEN` | cap | Clau d'aplicació del portal de dades obertes, per tenir límits de consulta més alts (servidor Python). |

Si canvieu `CEO_MCP_CACHE_DIR`, poseu el mateix valor als dos servidors perquè comparteixin els fitxers. A la majoria d'assistents, les variables es posen dins la configuració del servidor amb una clau `env`:

```json
{
  "mcpServers": {
    "ceo": {
      "command": "uv",
      "args": ["run", "--directory", "/ruta/a/ceo-mcp", "ceo-mcp"],
      "env": {
        "CEO_MCP_CACHE_DIR": "/ruta/a/la/cache",
        "CEO_MCP_MAX_DATASETS": "8"
      }
    }
  }
}
```

A Codex, la clau equivalent és una taula `env` dins la secció del servidor:

```toml
[mcp_servers.ceo.env]
CEO_MCP_CACHE_DIR = "/ruta/a/la/cache"
```

Si voleu comparar molts estudis alhora a partir dels seus fitxers individuals, augmenteu `CEO_MCP_MAX_DATASETS` perquè no s'hagin de tornar a carregar. Per a sèries llargues, és millor fer servir els fitxers acumulats.

---

## 13. Preguntes freqüents

**Funciona amb ChatGPT, Gemini o Copilot, a més de Claude?**
Funciona amb qualsevol assistent que admeti servidors MCP locals: Claude Code, Claude Desktop, Codex (CLI i extensió per a l'editor), Gemini CLI, Cursor, GitHub Copilot a VS Code i altres. Les instruccions de cadascun són a l'[apartat 3](#3-connectar-lassistent).

**Necessito el servidor R?**
No. El servidor Python fa tota la feina de cerca, documents i estadística descriptiva. El servidor R és útil si voleu intervals de confiança o proves estadístiques basades en el disseny.

**Les xifres coincideixen amb les que publica el CEO?**
Haurien de coincidir quan es fan les mateixes opcions: mateix pes, NS/NC inclosos i mateixa base. Per defecte, les freqüències mantenen els NS/NC, com les taules del CEO. Si trobeu diferències, compareu el bloc `method` amb la nota metodològica de les taules publicades.

**Els dos servidors donen les mateixes xifres?**
Sí, els percentatges, les mitjanes i les bases coincideixen, perquè apliquen les mateixes regles de selecció de casos. Només canvien els errors típics i les proves.

**Els fitxers acumulats donen les mateixes xifres que els de cada estudi?**
Per a les onades comprovades (REO 1145, 1167 i 1169), sí, exactament. Tingueu en compte que el CEO pot revisar els fitxers acumulats quan hi afegeix onades.

**Quina diferència hi ha entre analitzar un fitxer acumulat i un d'un sol estudi?**
Cap, per a una sola onada: filtreu per `REO`. L'avantatge del fitxer acumulat és que permet sèries i agregar onades (per exemple, tot un any) en una sola crida.

**Puc fer regressions o models?**
No des de l'assistent: les eines calculen freqüències, taules creuades i mitjanes. Per a models, des d'R podeu carregar l'estudi amb `ceostats::load_study()` i treballar amb `ds$data`, o descarregar els microdades des de l'enllaç que dona `ceo_get_study`.

**Les dades surten del meu ordinador?**
Els servidors només descarreguen dades públiques del portal de dades obertes de la Generalitat i fan els càlculs localment. Els resultats els rep l'assistent d'IA que feu servir, com qualsevol altra part de la conversa.

**L'assistent pot inventar-se xifres?**
Les xifres que surten de les eines són càlculs reals sobre els microdades. El risc és que l'assistent les resumeixi malament o que doni una xifra sense haver cridat cap eina. Per això cada resultat inclou el bloc `method`: demaneu-li que el mostri si dubteu d'un número.

**Com cito l'eina?**
Citeu sempre l'estudi del CEO (vegeu l'[apartat 10](#10-com-informar-dels-resultats)). Si voleu esmentar l'eina: *ceo-mcp*, https://github.com/jordi-munoz/ceo-mcp.

**On puc informar d'errors o fer suggeriments?**
A la pàgina d'*issues* del repositori: https://github.com/jordi-munoz/ceo-mcp/issues.
