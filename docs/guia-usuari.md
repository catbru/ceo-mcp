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

El projecte té dos servidors:

| Servidor | Llenguatge | Què fa | Cal? |
|---|---|---|---|
| `ceo` | Python | Cerca al registre, lectura de documents, exploració de variables i estadístics descriptius (freqüències, taules, mitjanes). | Sí |
| `ceo-stats` | R | Estimacions amb el paquet `survey`: errors típics, intervals de confiança, efectes de disseny i proves basades en el disseny. | Opcional |

El servidor Python és el punt d'entrada: amb ell es troben els estudis i les variables. El servidor R afegeix la part inferencial. Tots dos comparteixen la carpeta de fitxers descarregats, de manera que un fitxer baixat per un l'aprofita l'altre, i apliquen les mateixes regles de selecció de casos, de manera que els percentatges i les bases coincideixen.

Totes les eines són de només lectura: els servidors no modifiquen res i no necessiten cap compte ni clau d'accés.

### Què aporta respecte de les taules publicades

El CEO ja publica taules de resultats de cada baròmetre. El servidor és útil quan voleu alguna cosa que les taules no donen: un creuament que no s'ha publicat, una submostra (per exemple, només els menors de 35 anys), una mitjana per grups, la mateixa pregunta en diverses onades, o l'interval de confiança d'una xifra.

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

S'instal·la el paquet `ceostats` amb les seves dependències (`haven`, `survey`, `mcptools`, `ellmer`, `jsonlite`, `digest`).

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

Aquest flux és a les instruccions del servidor i a la descripció de cada eina, perquè alguns assistents no llegeixen les instruccions generals del servidor. Si ja coneixeu l'estudi i la variable, podeu demanar directament l'anàlisi.

### Python o R?

| Voleu... | Feu servir |
|---|---|
| Percentatges, taules i mitjanes, com les taules del CEO | Python (`ceo_frequencies`, `ceo_crosstab`, `ceo_summarize`) |
| Saber si una diferència és més gran que l'error mostral | R (`ceo_svy_crosstab`, `ceo_svy_mean`) |
| L'interval de confiança d'un percentatge | R (`ceo_svy_frequencies`) |
| Treballar amb un fitxer CSV sense etiquetes | Python |

Si teniu tots dos servidors connectats, podeu dir a l'assistent quin voleu ("amb intervals de confiança", "amb el servidor R"). Si no ho dieu, triarà segons la pregunta.

### Com fer bones preguntes

L'assistent funciona millor si li doneu la informació que tingueu:

| Menys precís | Més precís |
|---|---|
| "Què pensen els catalans de la independència?" | "Al BOP de la 2a onada de 2026 (REO 1169), quin percentatge vol que Catalunya sigui un Estat independent, sense comptar els NS/NC?" |
| "Com ha evolucionat el suport a la independència?" | "Compara ACTITUD_INDEPENDENCIA als REO 1145, 1167 i 1169, excloent no ho sap i no contesta, amb intervals de confiança." |
| "Els joves són més de dretes?" | "Calcula la mitjana d'autoubicació ideològica (0-10) per grups d'edat al REO 1169 i digues si les diferències són significatives." |

No cal que sapigueu els noms de les variables: l'assistent els buscarà.

### Els números REO

Cada estudi té un número REO únic. Les eines l'accepten en diverses formes: `1169`, `"1169"`, `"REO1169"` o `"REO 1169"`. El número apareix a la fitxa de cada estudi al [portal de dades obertes](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e) i a la web del CEO.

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

Mostra els fitxers de microdades que hi ha a la memòria en aquest moment i la carpeta de la memòria cau. Per defecte el servidor en manté 4 alhora; quan se n'obre un cinquè, descarta el que fa més temps que no s'ha fet servir (es torna a carregar des del disc sense descarregar-lo).

---

## 7. Les eines del servidor R

El servidor R té tres eines, equivalents a les tres eines d'anàlisi del servidor Python. Seleccionen els casos amb les mateixes regles, de manera que els percentatges, les mitjanes i les bases coincideixen. El que hi afegeixen és la part inferencial:

* **error típic** de cada percentatge o mitjana;
* **interval de confiança** (per defecte al 95 %); per als percentatges, un interval logit, que no surt mai de l'interval 0-100;
* **efecte de disseny** (`deff`): quant augmenta la variància respecte d'una mostra aleatòria simple amb el mateix nombre de casos;
* **proves basades en el disseny**: Rao-Scott per a les taules creuades i una prova de Wald per comparar mitjanes entre grups.

### Paràmetres

Els mateixos que al servidor Python, amb tres diferències:

| Paràmetre | Què fa |
|---|---|
| `filters`, `exclude_codes` | S'escriuen com a text: `"EDAT_GR=1,2; SEXE=2"` o `"P29=98,99"`. Variables separades per punt i coma; codis, per comes. |
| `cluster`, `strata` | Variables de conglomerat (unitat primària de mostreig) i d'estrat, si el fitxer en té. Sense elles, la mostra es tracta com una mostra aleatòria simple ponderada. |
| `conf_level` | Nivell de confiança dels intervals (per defecte 0,95). |

### 7.1 `ceo_svy_frequencies`: percentatges amb intervals

**Exemple.** *"Quin percentatge vol la independència al REO 1169, sense NS/NC, amb l'interval de confiança?"*

```json
{"reo": "1169", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true}
```

```json
"rows": [
  {"code": 1, "label": "Sí", "percent": 46.47, "se": 1.15, "ci_low": 44.22, "ci_high": 48.74,
   "deff": 1.001, "n_unweighted": 869, "n_weighted": 869},
  {"code": 2, "label": "No", "percent": 53.53, "se": 1.15, "ci_low": 51.26, "ci_high": 55.78,
   "deff": 1.001, "n_unweighted": 1001, "n_weighted": 1001}
]
```

| Resposta | % | Error típic | IC 95 % | n |
|---|---|---|---|---|
| Sí | 46,5 | 1,15 | 44,2 – 48,7 | 869 |
| No | 53,5 | 1,15 | 51,3 – 55,8 | 1.001 |

Els percentatges i la base (1.870) són els mateixos que dona `ceo_frequencies`. L'efecte de disseny és 1 perquè en aquest estudi tots els pesos valen 1 i no s'han indicat conglomerats ni estrats.

El bloc `method` hi afegeix tres camps:

```json
"design": "weights only: no cluster or strata variables, treated as weighted simple random sampling",
"variance": "Taylor linearisation (R survey 4.4.2)",
"confidence_level": 0.95
```

### 7.2 `ceo_svy_crosstab`: taula creuada amb intervals

**Exemple.** *"Varia el suport a la independència segons l'edat al REO 1169? Dona'm els intervals de confiança."*

```json
{"reo": "1169", "row": "ACTITUD_INDEPENDENCIA", "column": "EDAT_GR"}
```

Fila "Sí" (percentatges per columna):

| Edat | % Sí | Error típic | IC 95 % | n |
|---|---|---|---|---|
| 18-24 | 40,6 | 3,59 | 33,8 – 47,9 | 187 |
| 25-34 | 36,9 | 3,14 | 30,9 – 43,2 | 236 |
| 35-49 | 41,1 | 2,25 | 36,8 – 45,6 | 479 |
| 50-64 | 45,8 | 2,13 | 41,7 – 50,0 | 548 |
| Més de 64 | 46,9 | 2,13 | 42,8 – 51,1 | 550 |

```json
"association": {
  "rao_scott_f": 1.309, "df_num": 12, "df_den": 23988, "p_value": 0.2053, "cramers_v": 0.0512,
  "note": "Rao-Scott second-order correction; Cramer's V from weights normalised to the unweighted n."
}
```

Els intervals mostren per què no es pot parlar de diferències per edat: el de 25-34 anys (30,9 – 43,2) i el de més de 64 (42,8 – 51,1) gairebé es toquen, i els altres se solapen. La prova de Rao-Scott dona p = 0,21, pràcticament igual que la prova aproximada del servidor Python (0,20), perquè aquí tots els pesos valen 1.

Amb `"percent": "row"` cada fila suma 100, i amb `"percent": "total"` sumen 100 totes les cel·les.

### 7.3 `ceo_svy_mean`: mitjanes amb intervals i prova de diferències

**Exemple.** *"La mitjana d'autoubicació ideològica és diferent entre homes i dones al REO 1169?"*

```json
{"reo": "1169", "variable": "IDEOL_0_10", "by": "SEXE"}
```

| Grup | Mitjana | Error típic | IC 95 % | n |
|---|---|---|---|---|
| **Total** | **4,27** | 0,044 | 4,18 – 4,36 | 1.900 |
| Masculí | 4,33 | 0,064 | 4,21 – 4,46 | 930 |
| Femení | 4,21 | 0,061 | 4,09 – 4,33 | 970 |

```json
"equal_means_test": {
  "f": 1.851, "df_num": 1, "df_den": 1898, "p_value": 0.1739,
  "note": "Design-based Wald test that all group means are equal."
}
```

Els homes s'ubiquen una dècima més a la dreta, però la diferència no és significativa (p = 0,17). Amb `"by": "EDAT_GR"` la prova dona p = 0,79: tampoc no hi ha diferències per edat.

Com a `ceo_summarize`, els codis "no ho sap" i "no contesta" s'exclouen per defecte (aquí, 100 casos).

### 7.4 Fer servir les funcions directament des d'R

Les funcions del paquet també es poden cridar des d'R, sense cap assistent:

```r
library(ceostats)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_crosstab(ds, "ACTITUD_INDEPENDENCIA", "SEXE", drop_dk_na = TRUE, filters = "EDAT_GR=1,2")
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")
```

`ds$data` és el fitxer llegit amb `haven`, amb les etiquetes de variables i valors, i el podeu analitzar amb qualsevol altre paquet d'R.

---

## 8. Exemples complets

### 8.1 Evolució d'una pregunta entre onades

**Pregunta:** *"Com ha evolucionat el suport a la independència en els tres darrers baròmetres, sense comptar els que no saben o no contesten?"*

L'assistent:

1. Busca els baròmetres recents amb `ceo_search_studies` (`{"collection": "bop", "year_from": 2025}`).
2. Comprova que la variable existeix a tots tres amb `ceo_list_variables` (`{"reos": ["1145", "1167", "1169"], "search": "estat independent"}`).
3. Calcula la freqüència a cada estudi amb `ceo_frequencies` i `"drop_dk_na": true`, o amb `ceo_svy_frequencies` si voleu els intervals.

Resultat:

| Onada | REO | Treball de camp | Sí | No | Base (n) | NS/NC exclosos |
|---|---|---|---|---|---|---|
| 3a onada 2025 | 1145 | 13/10 – 11/11/2025 | 42,8 % | 57,3 % | 1.841 | 159 |
| 1a onada 2026 | 1167 | 21/05 – 25/05/2026 | 47,1 % | 52,9 % | 1.911 | 89 |
| 2a onada 2026 | 1169 | 01/09 – 05/10/2026 | 46,5 % | 53,5 % | 1.870 | 130 |

Abans de comparar onades, cal comprovar al qüestionari de cada estudi que la pregunta i les opcions de resposta són les mateixes. Aquí el nom de la variable es manté, però el número de pregunta canvia (39, 32 i 36), és a dir, la pregunta ocupa un lloc diferent al qüestionari i les preguntes prèvies poden ser diferents.

Per saber si els canvis són més grans que l'error mostral: l'error típic de cada percentatge és d'uns 1,15 punts (és el que dona `ceo_svy_frequencies` per al REO 1169, i els altres dos estudis tenen mides i percentatges semblants). L'error típic de la diferència entre dues onades independents és d'uns 1,6 punts, i el marge al 95 %, d'uns ±3,2 punts. La pujada entre la 3a onada de 2025 i la 1a de 2026 (4,3 punts) el supera; la diferència entre les dues onades de 2026 (0,6 punts) no. Recordeu que aquests errors no tenen en compte el disseny per conglomerats (vegeu l'[apartat 9.3](#93-inferència)).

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

### 9.3 Inferència

Els dos servidors tracten la inferència de manera diferent:

| | Servidor Python | Servidor R |
|---|---|---|
| Error típic | Només per a mitjanes, amb la mida efectiva de Kish | Per a percentatges, cel·les i mitjanes, per linearització de Taylor |
| Intervals de confiança | No | Sí (logit per als percentatges) |
| Prova a les taules | Khi quadrat amb els pesos reescalats a la n | Rao-Scott (correcció de segon ordre) |
| Comparació de mitjanes | No | Prova de Wald |
| Conglomerats i estrats | No | Sí, si el fitxer té les variables (`cluster`, `strata`) |

Cap dels dos pot tenir en compte el disseny real si el fitxer no inclou les variables de conglomerat i d'estrat, i el registre no les publica per a la majoria d'estudis. Els baròmetres fan servir un mostreig polietàpic: seccions censals en estrats, rutes aleatòries i quotes. Sense les variables de disseny, l'error real és probablement una mica més gran que el que s'obté. Interpreteu les proves amb prudència i desconfieu de les diferències que just superen el llindar.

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
* si doneu un interval, el nivell de confiança i que no té en compte el disseny per conglomerats (si és el cas).

**Exemple de redacció:**

> Segons el Baròmetre d'Opinió Política de la 2a onada de 2026 del CEO (REO 1169, treball de camp de l'1 de setembre al 5 d'octubre de 2026), el 46,5 % de les persones amb opinió vol que Catalunya esdevingui un Estat independent (interval de confiança al 95 %: 44,2 – 48,7 %) i el 53,5 % no ho vol (n = 1.870; s'exclouen les respostes "no ho sap" i "no contesta"; dades ponderades amb PONDERA; l'interval no té en compte el disseny per conglomerats).

**Font recomanada:**

> Centre d'Estudis d'Opinió. *Baròmetre d'Opinió Política. 2a onada 2026* (REO 1169). Microdades anonimitzades. Registre d'Estudis d'Opinió, Generalitat de Catalunya. Consultat a través de ceo-mcp.

Podeu demanar a l'assistent que acompanyi cada xifra d'aquesta informació. Ho té indicat a la descripció de les eines, però convé recordar-ho si genereu un informe.

---

## 11. Resolució de problemes

### Missatges `BLOCKED`

Quan una petició no es pot fer, els servidors responen amb un missatge que comença per `BLOCKED` i diu quina eina ho resol. L'assistent normalment ho corregeix sol.

| Missatge | Causa | Solució |
|---|---|---|
| `'xxx' is not a valid REO number` | El número no és vàlid. | Buscar l'estudi amb `ceo_search_studies`. |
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

Si voleu comparar moltes onades alhora, augmenteu `CEO_MCP_MAX_DATASETS` perquè no s'hagin de tornar a carregar els fitxers.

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
