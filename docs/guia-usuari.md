# Guia d'usuari de ceo-mcp

Aquesta guia explica com instal·lar i fer servir `ceo-mcp`, un servidor MCP escrit en R que permet a un assistent d'IA consultar el Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió (CEO) i analitzar-ne els microdades. Funciona amb qualsevol assistent compatible amb el protocol MCP: Claude (Claude Code i Claude Desktop), OpenAI Codex, Gemini CLI, Cursor, GitHub Copilot a VS Code i altres.

Està pensada per a investigadors, estudiants i periodistes que treballen amb enquestes del CEO. Un cop instal·lat, no cal saber programar: les preguntes es fan en llenguatge natural i l'assistent tria les eines. La guia mostra igualment les crides que fa l'assistent per sota, perquè és la manera de saber exactament què s'ha calculat. Si treballeu amb R, també podeu cridar les mateixes funcions directament (vegeu l'[apartat 6.12](#612-fer-servir-les-funcions-des-dr)).

Tots els exemples són reals. Es van obtenir el desembre de 2026 amb els Baròmetres d'Opinió Política (BOP) de 2025 i 2026. Si repetiu les consultes més endavant, els resultats de les cerques poden canviar perquè el registre s'actualitza; els resultats d'un estudi concret no canvien.

## Índex

1. [Què fa](#1-què-fa)
2. [Instal·lació](#2-installació)
3. [Connectar l'assistent](#3-connectar-lassistent)
4. [Comprovar que funciona](#4-comprovar-que-funciona)
5. [Com s'hi treballa](#5-com-shi-treballa)
6. [Les eines](#6-les-eines)
7. [Exemples complets](#7-exemples-complets)
8. [Qüestions metodològiques](#8-qüestions-metodològiques)
9. [Com informar dels resultats](#9-com-informar-dels-resultats)
10. [Resolució de problemes](#10-resolució-de-problemes)
11. [Configuració avançada](#11-configuració-avançada)
12. [Preguntes freqüents](#12-preguntes-freqüents)

---

## 1. Què fa

El REO recull tots els estudis d'opinió de la Generalitat de Catalunya: els del CEO (baròmetres, òmnibus, estudis sociopolítics, etc.) i els que encarreguen altres departaments. De cada estudi en publica:

* **Metadades**: títol, dates del treball de camp, univers, mida de la mostra, error mostral, promotor, mètode de recollida.
* **Documents** en PDF: fitxa tècnica, qüestionaris, informes de resultats i taules estadístiques.
* **Microdades** anonimitzades, quan n'hi ha: normalment un fitxer SPSS (`.sav`), sovint també un CSV.

A més, el CEO publica [microdades acumulades](https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades): fitxers que reuneixen totes les onades d'una sèrie, com ara tots els Baròmetres presencials des del 2014. No són al registre, però el servidor també hi pot treballar (vegeu l'[apartat 6.4](#64-ceo_list_merged_datasets-les-microdades-acumulades)).

El servidor permet a l'assistent:

* cercar estudis al registre i consultar-ne la fitxa completa;
* llegir els documents PDF o buscar-hi una expressió;
* explorar les variables dels microdades (noms, etiquetes, codis);
* calcular percentatges, taules creuades, mitjanes i sèries d'onades **ponderades**, amb errors típics, intervals de confiança i proves estadístiques, i amb el detall de com s'han calculat.

Quan el fitxer recull el disseny mostral (com els Baròmetres recents), el servidor el fa servir automàticament per calcular els errors. Totes les eines són de només lectura: el servidor no modifica res i no necessita cap compte ni clau d'accés.

### Què aporta respecte de les taules publicades

El CEO ja publica taules de resultats de cada baròmetre. El servidor és útil quan voleu alguna cosa que les taules no donen: un creuament que no s'ha publicat, una submostra (per exemple, només els menors de 35 anys), una mitjana per grups, l'evolució d'una pregunta al llarg de deu anys d'onades, o l'interval de confiança d'una xifra.

---

## 2. Instal·lació

Requisits: R 4.1 o posterior. Des d'R:

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp")
```

S'instal·la el paquet `ceomcp` amb les seves dependències (`haven`, `survey`, `httr2`, `pdftools`, `mcptools`, `ellmer`, `jsonlite`, `digest`, `tidyselect`). A Windows, R pot dir que cal instal·lar Rtools: no cal, el paquet és R pur.

Necessitareu la ruta de `Rscript`. A macOS i Linux normalment n'hi ha prou amb `Rscript`. A Windows sovint no és al `PATH`; la ruta és del tipus `C:\Program Files\R\R-4.5.2\bin\Rscript.exe`.

A Linux, `pdftools` necessita la biblioteca poppler (per exemple, `sudo apt install libpoppler-cpp-dev` a Debian i Ubuntu). A Windows i macOS ja ve inclosa.

---

## 3. Connectar l'assistent

Tots els assistents necessiten el mateix: l'ordre `Rscript` amb els arguments `-e ceomcp::serve()`. Si l'assistent no troba `Rscript`, poseu-hi la ruta completa. A Windows, escriviu les rutes dins els fitxers JSON amb barres dobles o amb barres normals: `"C:\\Program Files\\R\\R-4.5.2\\bin\\Rscript.exe"` o `"C:/Program Files/R/R-4.5.2/bin/Rscript.exe"`.

La primera anàlisi d'un estudi en descarrega els microdades, i una sèrie de moltes onades pot trigar uns 15 segons. Pot ser més que el temps d'espera per defecte d'alguns assistents; quan l'assistent ho permet, els exemples d'aquest apartat l'augmenten.

### Claude Code

```bash
claude mcp add ceo -- Rscript -e "ceomcp::serve()"
```

Comproveu-ho amb `claude mcp list`, o amb `/mcp` dins d'una sessió.

### Claude Desktop

A *Settings > Developer > Edit Config* s'obre el fitxer `claude_desktop_config.json` (a Windows, `%APPDATA%\Claude\claude_desktop_config.json`; a macOS, `~/Library/Application Support/Claude/claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"]
    }
  }
}
```

Si el fitxer ja tenia altres servidors, afegiu-hi aquest dins el mateix bloc `mcpServers`, separat amb una coma. Deseu i **reinicieu Claude Desktop del tot** (tanqueu-lo també des de la safata del sistema).

### OpenAI Codex (CLI i extensió per a l'editor)

```bash
codex mcp add ceo -- Rscript -e "ceomcp::serve()"
```

O bé, al fitxer `~/.codex/config.toml`:

```toml
[mcp_servers.ceo]
command = "Rscript"
args = ["-e", "ceomcp::serve()"]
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
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"],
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
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"]
    }
  }
}
```

Les eines estan disponibles en el mode agent de Copilot Chat.

### Altres assistents i connexió per HTTP

Qualsevol altre client MCP es configura amb la mateixa ordre i arguments. Si el client es connecta a una adreça en lloc de llançar el procés, engegueu el servidor en mode HTTP:

```bash
Rscript -e "ceomcp::serve('http', port = 8000)"
```

---

## 4. Comprovar que funciona

Abans de connectar cap assistent, comproveu que l'ordinador arriba al registre i pot llegir uns microdades:

```bash
Rscript -e "ceomcp::check()"
```

Per defecte carrega el REO 1169 (BOP, 2a onada 2026). La sortida ha de ser semblant a aquesta:

```
Cache directory: C:/Users/nom/.cache/ceo-mcp
Register reachable: 1314 studies.
REO 1169: Baròmetre d'Opinió Política. 2a onada 2026
  documents: fitxa_tecnica, questionari_1, questionari_2, informe_resultats_1, taules_estadistiques_1, taules_estadistiques_2
  microdata: sav, csv
  loaded https://documents.dadesobertes.gencat.cat/ceo/docs/REO1169_microdades_anonimitzades.sav: 2000 rows, 320 variables
  detected weight: PONDERA
  design variables: cluster = SECCIO_TEORICA/ID_RUTA; strata = CLUSTER_24
```

Si penseu treballar amb les microdades acumulades dels Baròmetres presencials, descarregueu-les abans amb el mateix ordre. El fitxer fa uns 250 MB, i la descàrrega pot trigar més que el temps que l'assistent espera una eina:

```bash
Rscript -e "ceomcp::check('bop_presencial')"
```

```
Merged dataset bop_presencial : downloading or checking for a new version...
  loaded https://documents.dadesobertes.gencat.cat/ceo/docs/microdades_anonimitzades_bop_presencial.sav: 61838 rows, 1560 variables
  detected weight: PONDERA
  design variables: cluster = SECCIO_TEORICA/ID_RUTA; strata = CLUSTER_24/CLUSTER_21
  waves: 34 (REO 746 to 1169)
```

La primera vegada que s'obre un estudi, el servidor en descarrega els fitxers i els desa a la memòria cau (vegeu l'[apartat 11](#11-configuració-avançada)). Les consultes següents sobre el mateix estudi són immediates.

---

## 5. Com s'hi treballa

### El flux recomanat

1. **Trobar l'estudi** amb `ceo_search_studies`, o anar directament a `ceo_get_study` si ja sabeu el número REO. Per a sèries d'onades, `ceo_list_merged_datasets`.
2. **Llegir el qüestionari** amb `ceo_read_document`, per conèixer la redacció exacta de la pregunta.
3. **Localitzar la variable** amb `ceo_list_variables` i veure'n els codis amb `ceo_describe_variables`.
4. **Analitzar** amb `ceo_frequencies`, `ceo_crosstab`, `ceo_summarize` o `ceo_trend`.

Aquest flux és a la descripció de les eines, que és el que llegeix l'assistent. Si ja coneixeu l'estudi i la variable, podeu demanar directament l'anàlisi.

### Com fer bones preguntes

L'assistent funciona millor si li doneu la informació que tingueu:

| Menys precís | Més precís |
|---|---|
| "Què pensen els catalans de la independència?" | "Al BOP de la 2a onada de 2026 (REO 1169), quin percentatge vol que Catalunya sigui un Estat independent, sense comptar els NS/NC?" |
| "Com ha evolucionat el suport a la independència?" | "Amb les microdades acumulades dels Baròmetres presencials, dona'm l'evolució d'ACTITUD_INDEPENDENCIA onada a onada, sense NS/NC." |
| "Els joves són més de dretes?" | "Calcula la mitjana d'autoubicació ideològica (0-10) per grups d'edat al REO 1169 i digues si les diferències són significatives." |

No cal que sapigueu els noms de les variables: l'assistent els buscarà.

### Els números REO i els fitxers acumulats

Cada estudi té un número REO únic. Les eines l'accepten en diverses formes: `1169`, `"1169"`, `"REO1169"` o `"REO 1169"`. El número apareix a la fitxa de cada estudi al [portal de dades obertes](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e) i a la web del CEO.

A les eines de microdades, en lloc d'un número REO també es pot posar l'identificador d'un fitxer acumulat, com ara `"bop_presencial"`.

### Filtres i exclusions

Els filtres i les exclusions s'escriuen com a text: el nom de la variable, un igual i els codis separats per comes; diverses variables, separades per punt i coma.

| Volem | Paràmetre |
|---|---|
| Només dones | `"filters": "SEXE=2"` |
| Només de 18 a 34 anys | `"filters": "EDAT_GR=1,2"` |
| Dones de 18 a 34 anys | `"filters": "SEXE=2; EDAT_GR=1,2"` |
| Només l'onada REO 1169 d'un fitxer acumulat | `"filters": "REO=1169"` |
| Treure els codis 98 i 99 de P29 | `"exclude_codes": "P29=98,99"` |

---

## 6. Les eines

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
    "snippet": "... 1. Una regió d'Espanya\n2. Una comunitat autònoma d'Espanya\n3. Un Estat dins una Espanya federal\n4. Un Estat independent\n98. No ho sap (No llegiu)\n99. No contesta (No llegiu)\n\n36. I, més concretament, vol que Catalunya esdevingui un Estat independent?\n(Indicador: ACTITUD_INDEPENDENCIA)\nLlegiu opcions de resposta – Només ..."
  }]
}
```

El qüestionari del CEO indica el nom de la variable (`Indicador: ACTITUD_INDEPENDENCIA`). Això fa molt més fàcil trobar-la als microdades.

**Exemple de lectura.** *"Llegeix la fitxa tècnica del REO 1169."*

```json
{"reo": "1169", "document": "fitxa_tecnica", "max_chars": 2500}
```

El resultat inclou el text (`"text"`), les pàgines retornades (`"pages_returned"`) i, si el document continua, la pàgina on cal reprendre la lectura (`"next_start_page"`). En aquest cas, la fitxa tècnica explica el disseny mostral: mostra aleatòria estratificada de seccions censals en 6 estrats, rutes aleatòries per als habitatges i quotes per als individus.

### 6.4 `ceo_list_merged_datasets`: les microdades acumulades

Llista els fitxers acumulats del CEO, amb l'identificador que cal fer servir a les altres eines:

| Identificador | Fitxer |
|---|---|
| `bop_presencial` | Baròmetre d'Opinió Política, onades presencials des del 2014 |
| `bop_telefonica` | Baròmetre d'Opinió Política, onades telefòniques del 2006 al 2013 |
| `context` | Enquestes de context |
| `vdg_telefonica`, `vdg_presencial`, `vdg_autoadministrada` | Valoració del Govern, segons el mètode de recollida |
| `debats` | Debats |
| `longitudinal` | Enquesta longitudinal |

L'identificador substitueix el número REO a `ceo_list_variables`, `ceo_describe_variables`, `ceo_frequencies`, `ceo_crosstab`, `ceo_summarize` i `ceo_trend`. Cada entrevista conserva el número REO de la seva onada a la variable `REO`, de manera que es pot filtrar una onada (`"filters": "REO=1169"`) o un any (`"filters": "ANY=2025"`).

Coses a saber:

* **Mida.** El fitxer dels Baròmetres presencials té 61.838 entrevistes de 34 onades i 1.560 variables, i fa uns 250 MB. El servidor no el carrega sencer: llegeix els noms i les etiquetes de la capçalera, i de les dades només les columnes que necessita cada anàlisi (uns segons la primera vegada; després, a l'instant).
* **Variables buides.** Moltes preguntes només es van fer en algunes onades. Al fitxer dels Baròmetres, el 80 % de les cel·les són buides.
* **Actualitzacions.** El CEO afegeix les onades noves a aquests fitxers. El servidor comprova un cop al dia si n'hi ha una versió nova i, si n'hi ha, la torna a descarregar.
* **Documentació.** No tenen qüestionari propi: cal llegir el de cada onada, amb `ceo_read_document` i el número REO de l'onada. Les guies d'ús dels fitxers acumulats de Valoració del Govern i de l'enquesta longitudinal que enllaça la web del CEO no estaven disponibles quan es va escriure aquesta guia.

### 6.5 `ceo_list_variables`: buscar variables

Llista o cerca les variables dels microdades d'un o més estudis o fitxers acumulats (fins a 10). La primera crida sobre un estudi en descarrega el fitxer.

| Paràmetre | Què fa |
|---|---|
| `reos` | Números REO o identificadors de fitxers acumulats. |
| `search` | Paraules que han d'aparèixer **totes** al nom o a l'etiqueta de la variable. No distingeix accents ni majúscules. |
| `include_value_labels` | `true` per buscar també dins les etiquetes dels valors. |
| `file_index` | Quin fitxer fer servir si n'hi ha diversos (vegeu l'[apartat 10](#10-resolució-de-problemes)). |
| `limit` | Màxim de variables per estudi (per defecte 200). |

El resultat indica també la variable de ponderació detectada i, si n'hi ha, les variables de disseny mostral (`design_variables`), que les eines d'anàlisi fan servir automàticament.

**Exemple.** *"Quines variables d'ideologia esquerra-dreta hi ha al REO 1169?"*

```json
{"reos": ["1169"], "search": "esquerra dreta"}
```

```json
{
  "studies": [{
    "source": "1169",
    "n_rows": 2000,
    "n_variables": 320,
    "detected_weight": "PONDERA",
    "design_variables": {"cluster": ["SECCIO_TEORICA", "ID_RUTA"], "strata": "CLUSTER_24"},
    "matches": 11,
    "variables": [
      {"name": "IDEOL_0_10", "label": "28. Quan es parla de política, normalment s'utilitzen les expressions esquerra i dreta, indiqui on s'ubicaria vostè?", "n_value_labels": 4},
      {"name": "IDEOL_PP_0_10", "label": "29a. ... indiqui on ubicaria vostè. PP", "n_value_labels": 13},
      ...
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

El nom de la variable es manté, però el número de pregunta canvia a cada onada.

### 6.6 `ceo_describe_variables`: codis i etiquetes

Mostra, per a cada variable, l'etiqueta, el tipus, les etiquetes dels valors i els valors perduts declarats. Les categories marcades amb `"dk_na": true` són de tipus "no ho sap" o "no contesta". Per a variables numèriques sense etiquetes, mostra el rang i el nombre de valors diferents. Si un nom no existeix, el resultat el posa a `not_found` i suggereix noms semblants a `similar_names`.

**Exemple.** *"Quins codis té IDEOL_0_10 i com és el pes al REO 1169?"*

```json
{"reo": "1169", "variables": ["IDEOL_0_10", "PONDERA"]}
```

```json
{
  "variables": [
    {"name": "IDEOL_0_10", "type": "numeric", "n_nonmissing": 2000,
     "value_labels": [
       {"code": 0, "label": "Extrema esquerra", "dk_na": false},
       {"code": 10, "label": "Extrema dreta", "dk_na": false},
       {"code": 98, "label": "No ho sap", "dk_na": true},
       {"code": 99, "label": "No contesta", "dk_na": true}
     ]},
    {"name": "PONDERA", "label": "Coeficients de ponderació", "type": "numeric",
     "range": [1, 1], "n_distinct": 1}
  ]
}
```

Dues coses importants d'aquest resultat:

* A `IDEOL_0_10` només tenen etiqueta els extrems de l'escala (0 i 10) i els codis 98 i 99. Els valors de l'1 al 9 també existeixen, però no tenen etiqueta. Si calculeu una mitjana, cal treure el 98 i el 99, o la mitjana quedarà disparada cap amunt. `ceo_summarize` ho fa per defecte.
* `PONDERA` val 1 per a tots els casos en aquest estudi. Per tant, els resultats ponderats i sense ponderar coincideixen. Vegeu l'[apartat 8.1](#81-ponderació).

### 6.7 `ceo_frequencies`: percentatges

Calcula la distribució ponderada d'una variable, amb l'error típic, l'interval de confiança i l'efecte de disseny de cada percentatge.

| Paràmetre | Què fa |
|---|---|
| `reo`, `variable` | Estudi (o fitxer acumulat) i variable. |
| `weight` | `"auto"` (per defecte) busca la variable de ponderació; `"none"` calcula sense ponderar; o el nom d'una variable concreta. |
| `filters` | Manté només els casos amb aquests codis (vegeu l'[apartat 5](#filtres-i-exclusions)). |
| `drop_dk_na` | `true` per excloure les categories "no ho sap" / "no contesta". Per defecte `false`. |
| `exclude_codes` | Altres codis a excloure. |
| `keep_declared_missing` | `true` per mantenir els valors declarats perduts al fitxer SPSS. |
| `cluster`, `strata` | Disseny mostral: `"auto"` (per defecte), `"none"` o el nom d'una variable (vegeu l'[apartat 8.3](#83-disseny-mostral-i-inferència)). |
| `conf_level` | Nivell de confiança dels intervals (per defecte 0,95). |
| `file_index` | Fitxer de microdades, si n'hi ha diversos. |

Aquests paràmetres funcionen igual a `ceo_crosstab`, `ceo_summarize` i `ceo_trend`.

**Exemple.** *"Quin percentatge vol la independència al REO 1169?"*

```json
{"reo": "1169", "variable": "ACTITUD_INDEPENDENCIA"}
```

| Codi | Resposta | % | IC 95 % | n |
|---|---|---|---|---|
| 1 | Sí | 43,5 | 41,3 – 45,7 | 869 |
| 2 | No | 50,1 | 47,7 – 52,4 | 1.001 |
| 98 | No ho sap | 4,7 | 3,8 – 5,8 | 94 |
| 99 | No contesta | 1,8 | 1,3 – 2,5 | 36 |

Base: 2.000 entrevistes. Pes: `PONDERA`.

**El mateix sense NS/NC.**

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

El bloc `method` del resultat documenta l'exclusió i el disseny:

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
  "base_weighted": 1870,
  "design": "clusters: SECCIO_TEORICA; strata: CLUSTER_24",
  "variance": "Taylor linearisation (R survey 4.4.2)",
  "confidence_level": 0.95
}
```

Les dues xifres (43,5 % i 46,5 %) són correctes, però responen preguntes diferents. La primera és el percentatge sobre el total de la població; la segona, sobre els que tenen opinió. Quan doneu una xifra, digueu quina és.

El servidor ha fet servir les seccions censals com a conglomerats i els grups de seccions com a estrats. L'efecte de disseny és 1,08: l'error és un 4 % més gran que el d'una mostra aleatòria simple. Com canvia segons el disseny que es tingui en compte:

| Disseny | Error típic | IC 95 % | Efecte de disseny |
|---|---|---|---|
| Només pesos (`"cluster": "none", "strata": "none"`) | 1,15 | 44,2 – 48,7 | 1,00 |
| Només conglomerats (`"strata": "none"`) | 1,68 | 43,2 – 49,8 | 2,12 |
| Conglomerats i estrats (per defecte) | 1,20 | 44,1 – 48,9 | 1,08 |

Les respostes s'assemblen dins de cada secció censal, cosa que per si sola doblaria la variància. Però els estrats agrupen seccions de comportament polític semblant, i això compensa gairebé tot l'efecte. Per això cal fer servir conglomerats i estrats alhora: només conglomerats exageraria l'error.

### 6.8 `ceo_crosstab`: taula creuada

Creua dues variables i retorna, per a cada cel·la, el percentatge ponderat, l'error típic, l'interval de confiança i els recomptes; les bases de cada columna; i la prova de Rao-Scott amb la V de Cramér.

| Paràmetre | Què fa |
|---|---|
| `row`, `column` | Variable de files i variable de columnes. |
| `percent` | `column` (per defecte), `row` o `total`. |

Amb `column`, cada columna suma 100: és el que cal per comparar grups. Poseu la variable que defineix els grups a les columnes.

**Exemple.** *"Varia el suport a la independència segons l'edat al REO 1169?"*

```json
{"reo": "1169", "row": "ACTITUD_INDEPENDENCIA", "column": "EDAT_GR"}
```

| | 18-24 | 25-34 | 35-49 | 50-64 | Més de 64 |
|---|---|---|---|---|---|
| Sí | 40,6 | 36,9 | 41,1 | 45,8 | 46,9 |
| *IC 95 %* | *34,5 – 47,1* | *30,5 – 43,7* | *37,0 – 45,4* | *41,6 – 50,1* | *42,5 – 51,4* |
| No | 50,8 | 54,7 | 51,2 | 48,9 | 48,0 |
| No ho sap | 6,4 | 6,4 | 6,1 | 3,7 | 3,3 |
| No contesta | 2,1 | 2,1 | 1,7 | 1,6 | 1,8 |
| **Base (n)** | 187 | 236 | 479 | 548 | 550 |

```json
"association": {
  "rao_scott_f": 1.327, "df_num": 11.09, "df_den": 1708.37, "p_value": 0.2023, "cramers_v": 0.0512,
  "note": "Rao-Scott second-order correction; Cramer's V from weights normalised to the unweighted n."
}
```

Els grups de més edat diuen "Sí" una mica més sovint, però els intervals se solapen tots i la prova de Rao-Scott no permet afirmar que hi hagi associació (p = 0,20). La V de Cramér és molt baixa (0,05).

**Exemple amb filtre.** *"Entre els menors de 35 anys, hi ha diferències per sexe? Sense NS/NC."*

```json
{
  "reo": "1169",
  "row": "ACTITUD_INDEPENDENCIA",
  "column": "SEXE",
  "drop_dk_na": true,
  "filters": "EDAT_GR=1,2"
}
```

| | Masculí | Femení |
|---|---|---|
| Sí | 42,5 (35,1 – 50,3) | 41,7 (34,6 – 49,2) |
| No | 57,5 (49,7 – 64,9) | 58,3 (50,8 – 65,4) |
| **Base (n)** | 200 | 187 |

El bloc `method` recull el filtre i les exclusions:

```json
"filters": [{"variable": "EDAT_GR", "keep_codes": [1, 2], "labels": ["De 18 a 24 anys", "De 25 a 34 anys"]}],
"rows_after_filters": 423,
"excluded": [{"variable": "ACTITUD_INDEPENDENCIA", "reason": "don't know / no answer", "codes": [98, 99], "n": 36}],
"base_unweighted": 387
```

És a dir: dels 2.000 casos, 423 tenen entre 18 i 34 anys; d'aquests, se n'exclouen 36 que no saben o no contesten, i la taula es fa amb els 387 restants. No hi ha diferència entre homes i dones (p = 0,89). Amb bases d'uns 200 casos, els intervals fan uns ±7 punts.

### 6.9 `ceo_summarize`: mitjanes

Calcula la mitjana ponderada d'una variable numèrica (per exemple, una escala de 0 a 10), amb l'error típic, l'interval de confiança i l'efecte de disseny, en total o per grups. Si s'indiquen grups, fa una prova de Wald de si totes les mitjanes són iguals.

| Paràmetre | Què fa |
|---|---|
| `variable` | Variable numèrica. |
| `by` | Variable de grups (opcional). |
| `drop_dk_na` | Aquí és `true` per defecte, a diferència de les altres eines. |

**Exemple.** *"Quina és la mitjana d'autoubicació ideològica per edat al REO 1169? Les diferències són significatives?"*

```json
{"reo": "1169", "variable": "IDEOL_0_10", "by": "EDAT_GR"}
```

| Grup | Mitjana | Error típic | IC 95 % | n |
|---|---|---|---|---|
| **Total** | **4,27** | 0,046 | 4,18 – 4,36 | 1.900 |
| 18-24 | 4,39 | 0,146 | 4,10 – 4,67 | 178 |
| 25-34 | 4,34 | 0,148 | 4,05 – 4,63 | 223 |
| 35-49 | 4,30 | 0,104 | 4,10 – 4,50 | 463 |
| 50-64 | 4,23 | 0,082 | 4,07 – 4,39 | 519 |
| Més de 64 | 4,21 | 0,074 | 4,07 – 4,36 | 517 |

```json
"equal_means_test": {
  "f": 0.463, "df_num": 4, "df_den": 150, "p_value": 0.7631,
  "note": "Design-based Wald test that all group means are equal."
}
```

Escala de 0 (extrema esquerra) a 10 (extrema dreta). S'han exclòs 100 casos que no saben o no contesten (codis 98 i 99). Les mitjanes són gairebé iguals en tots els grups, i la prova ho confirma (p = 0,76): no es pot dir que els joves s'ubiquin més a la dreta. Els graus de llibertat del denominador (150) depenen del nombre de seccions i estrats, no del nombre d'entrevistes.

Per sexe (`"by": "SEXE"`): homes 4,33 (4,20 – 4,46), dones 4,21 (4,09 – 4,34), p = 0,18.

El resultat inclou un avís quan la variable té etiquetes de valor: recorda que cal comprovar que els codis de tipus "no ho sap" s'han exclòs abans d'interpretar la mitjana. Aquí ja s'han exclòs; ho confirma el bloc `method`.

### 6.10 `ceo_trend`: una pregunta onada a onada

Calcula la distribució d'una variable a cada onada d'un fitxer acumulat. Per a cada onada dona el número REO, el número de baròmetre, l'any i el mes, la base, el disseny i el percentatge i l'interval de confiança de cada categoria. Cada onada és una mostra independent i s'estima amb el seu propi disseny. Les onades del fitxer en què no es va fer la pregunta apareixen a part, a `waves_without_data`.

Accepta els mateixos paràmetres que `ceo_frequencies`, i `wave` si les onades s'identifiquen amb una variable diferent de `REO`.

**Exemple.** *"Com ha evolucionat el suport a la independència als Baròmetres presencials, sense NS/NC?"*

```json
{"reo": "bop_presencial", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true}
```

```json
{
  "categories": [{"code": 1, "label": "Sí"}, {"code": 2, "label": "No"}],
  "waves": [
    {"wave": 774, "bop_num": 34, "any": 2015, "mes": 2, "n_unweighted": 1832, "n_weighted": 1843.05,
     "percent": [47.91, 52.09], "ci_low": [45.12, 49.29], "ci_high": [50.71, 54.88],
     "design": "weights only, treated as weighted simple random sampling (design variables missing for 1832 analysed cases)"},
    ...
    {"wave": 1169, "bop_num": 65, "any": 2026, "mes": 9, "n_unweighted": 1870, "n_weighted": 1870,
     "percent": [46.47, 53.53], "ci_low": [44.11, 51.15], "ci_high": [48.85, 55.89],
     "design": "clusters: SECCIO_TEORICA; strata: CLUSTER_24; within each wave (REO)"}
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

Algunes onades amb l'interval i el disseny:

| Onada (REO) | Data | % Sí | IC 95 % | n | Disseny |
|---|---|---|---|---|---|
| 774 | 2/2015 | 47,9 | 45,1 – 50,7 | 1.832 | només pesos |
| 919 | 3/2019 | 52,3 | 48,7 – 56,0 | 1.387 | conglomerats |
| 1019 | 3/2022 | 47,9 | 45,6 – 50,2 | 1.828 | conglomerats i estrats |
| 1119 | 2/2025 | 41,0 | 38,3 – 43,8 | 1.835 | conglomerats i estrats |
| 1169 | 9/2026 | 46,5 | 44,1 – 48,9 | 1.870 | conglomerats i estrats |

Les dues primeres onades presencials (2014, REO 746 i 758) no tenen aquesta pregunta. El disseny disponible canvia al llarg de la sèrie (vegeu l'[apartat 8.3](#83-disseny-mostral-i-inferència)), i per això els intervals d'onades de mida semblant tenen amplades diferents. Els de 2019 i 2020 són els més amples, perquè aquelles onades tenen conglomerats però no estrats.

La sèrie completa triga uns 15 segons, perquè estima 32 onades per separat.

### 6.11 `ceo_loaded_datasets`: fitxers carregats

Mostra els fitxers de microdades que hi ha a la memòria en aquest moment, quantes columnes se n'han llegit i la carpeta de la memòria cau. Per defecte el servidor en manté 4 alhora; quan se n'obre un cinquè, descarta el que fa més temps que no s'ha fet servir (es torna a carregar des del disc sense descarregar-lo).

### 6.12 Fer servir les funcions des d'R

Les funcions del paquet també es poden cridar des d'R, sense cap assistent:

```r
library(ceomcp)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_crosstab(ds, "ACTITUD_INDEPENDENCIA", "SEXE", drop_dk_na = TRUE, filters = "EDAT_GR=1,2")
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")

bop <- load_study("bop_presencial")
svy_trend(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_frequencies(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE, filters = "ANY=2025")
```

Les columnes llegides es guarden a `ds$loaded`, amb les etiquetes de variables i valors de `haven`, i les podeu analitzar amb qualsevol altre paquet d'R. Per llegir-ne més: `ceomcp:::ds_frame(ds, c("VAR1", "VAR2"))`.

---

## 7. Exemples complets

### 7.1 Evolució d'una pregunta entre onades

**Pregunta:** *"Ha canviat el suport a la independència entre les darreres onades del Baròmetre, sense comptar els que no saben o no contesten?"*

Hi ha dues maneres de fer-ho:

* **Amb el fitxer acumulat** (recomanat): una sola crida a `ceo_trend` amb `"reo": "bop_presencial"` dona totes les onades (vegeu l'[apartat 6.10](#610-ceo_trend-una-pregunta-onada-a-onada)).
* **Amb els fitxers de cada estudi**: `ceo_list_variables` amb `{"reos": ["1145", "1167", "1169"], "search": "estat independent"}` per comprovar que la variable existeix a tots tres, i després `ceo_frequencies` a cada estudi.

Les dues vies donen exactament els mateixos percentatges. Les tres darreres onades:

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

### 7.2 Del qüestionari a la taula

**Pregunta:** *"Al darrer baròmetre, com valoren Salvador Illa per edats?"*

1. `ceo_list_variables` amb `{"reos": ["1169"], "search": "valoracio"}` troba 14 variables de valoració de líders, entre les quals `VAL_S_ILLA_0_10` ("49d. Valoració de l'actuació política de líders polítics: Salvador Illa").
2. `ceo_describe_variables` mostra quins codis són "no ho sap" o "no contesta" i si hi ha codis especials, per exemple per a qui no coneix el líder.
3. `ceo_read_document` amb `{"reo": "1169", "search": "Salvador Illa"}` mostra com es formula la pregunta i com es tracta qui no coneix el líder.
4. `ceo_summarize` amb `{"reo": "1169", "variable": "VAL_S_ILLA_0_10", "by": "EDAT_GR"}` dona la mitjana per grups d'edat i diu si les diferències són significatives.

El pas 2 és el que més importa. Si un codi com "no el coneix" no està etiquetat com a NS/NC, el servidor no l'exclourà automàticament i caldrà afegir-lo a `exclude_codes`.

### 7.3 Una submostra territorial

**Pregunta:** *"Quina és la distribució de preferències sobre la relació entre Catalunya i Espanya a la província de Girona?"*

1. `ceo_list_variables` amb `{"reos": ["1169"], "search": "provincia"}` troba `PROVINCIA`.
2. `ceo_describe_variables` amb `{"reo": "1169", "variables": ["PROVINCIA"]}` dona el codi de Girona.
3. `ceo_frequencies` amb `{"reo": "1169", "variable": "RELACIONS_CAT_ESP", "filters": "PROVINCIA=<codi>"}`.

Amb una mostra total de 2.000 casos, la submostra d'una província petita pot tenir només uns quants centenars de casos. Mireu sempre `base_unweighted` i l'amplada dels intervals abans d'interpretar el resultat. Per guanyar precisió, podeu fer la mateixa consulta amb el fitxer acumulat i diverses onades (`"filters": "PROVINCIA=<codi>; ANY=2025,2026"`).

### 7.4 Estudis sense microdades

Molts estudis, sobretot els antics i els de la col·lecció "Resta d'estudis de la Generalitat", només tenen documents. Per exemple, l'*Enquesta d'inserció laboral dels titulats i titulades de les universitats catalanes. 2026* (REO 1170) té 24.091 entrevistes, però no té microdades al registre. Si demaneu una anàlisi d'aquest estudi, el servidor respon:

```
BLOCKED: REO 1170 has no microdata in the register. Available documents: fitxa_tecnica, questionari_1, informe_resultats_1, taules_estadistiques_1. Use ceo_read_document instead.
```

En aquests casos, l'assistent pot llegir l'informe de resultats o les taules estadístiques en PDF amb `ceo_read_document`.

---

## 8. Qüestions metodològiques

### 8.1 Ponderació

Amb `weight="auto"`, el servidor busca una variable de ponderació pel nom (`PONDERA`, `PONDERACIO`, `PES`, `PESO`, `WEIGHT`, etc.) i, si no en troba cap, per l'etiqueta. Només accepta variables numèriques, sense etiquetes de valor i sense valors negatius. Si no en troba cap, calcula sense ponderar, i el bloc `method` ho indica amb `"weight": "none (unweighted)"`.

Podeu forçar una variable concreta (`"weight": "PES_ALTRE"`) o desactivar la ponderació (`"weight": "none"`).

Que el servidor trobi una variable de ponderació no vol dir que la mostra estigui ponderada. Als BOP de 2026, `PONDERA` val 1 per a tothom; els resultats ponderats i sense ponderar són idèntics. Per comprovar-ho en qualsevol estudi, mireu el rang de la variable de pes amb `ceo_describe_variables`, o compareu `base_unweighted` i `base_weighted` al bloc `method`.

### 8.2 "No ho sap", "no contesta" i valors perduts

| Tipus | Exemple | Tractament per defecte |
|---|---|---|
| Valors perduts del sistema | Cel·les buides | S'exclouen sempre. |
| Valors declarats perduts al fitxer SPSS | Codis marcats com a *missing* a SPSS | S'exclouen. Es mantenen amb `keep_declared_missing: true`. |
| Categories "no ho sap" / "no contesta" | Codis 98 i 99 als BOP | Percentatges, taules i sèries: **es mantenen**, com a les taules del CEO. Mitjanes: **s'exclouen**. Es controla amb `drop_dk_na`. |

El servidor reconeix les categories NS/NC per l'etiqueta ("no ho sap", "no contesta", "NS/NC", "no sabe", "don't know", etc.). `ceo_describe_variables` mostra quines ha reconegut (`"dk_na": true`). Si n'hi ha alguna altra que vulgueu excloure, com ara "no el coneix" o "no aplicable", afegiu-la amb `exclude_codes`.

Tota exclusió queda registrada al bloc `method`, amb el motiu, els codis i el nombre de casos.

### 8.3 Disseny mostral i inferència

Els Baròmetres presencials no són mostres aleatòries simples. Es trien seccions censals dins d'estrats (grups de seccions de comportament polític semblant), es fan rutes aleatòries dins de cada secció i s'apliquen quotes. Les entrevistes d'una mateixa secció s'assemblen entre elles, cosa que augmenta l'error, i els estrats el redueixen.

Els fitxers de microdades recullen aquest disseny en algunes variables:

| Variable | Què és | Onades presencials |
|---|---|---|
| `SECCIO_TEORICA` | Secció censal (unitat primària de mostreig), pseudoanonimitzada | Des del 2019 |
| `ID_RUTA` | Ruta dins de la secció | Des del 2019 |
| `CLUSTER_21` | Estrat (malgrat el nom) | Del 2022 al febrer del 2025 |
| `CLUSTER_24` | Estrat (malgrat el nom) | Des del juny del 2025 |

Les onades de 2014 a 2018 no tenen variables de disseny, i les de 2019 i 2020 tenen seccions però no estrats.

Amb els valors per defecte (`"cluster": "auto"`, `"strata": "auto"`):

* si totes les entrevistes analitzades tenen secció i estrat, es fan servir tots dos;
* si tenen secció però no estrat, només conglomerats (2019-2020);
* si en falta alguna, només pesos, i el bloc `method` ho diu (`"weights only ... (design variables missing for N analysed cases)"`);
* en els fitxers acumulats, els conglomerats i els estrats es defineixen dins de cada onada, perquè cada onada és una mostra independent.

Els errors es calculen per linealització de Taylor amb el paquet `survey` d'R. Els intervals dels percentatges són logit, que no surten mai de l'interval 0-100. Les taules creuades fan servir la correcció de Rao-Scott, i la comparació de mitjanes, una prova de Wald. L'efecte de disseny es calcula respecte d'una mostra aleatòria simple amb el mateix nombre de casos.

Quan només es poden fer servir els pesos, l'error real és probablement més gran que el que s'obté. Les onades de 2019 i 2020 en donen una idea: amb seccions però sense estrats, l'efecte de disseny és d'aproximadament 2. Interpreteu amb prudència les diferències que just superen el llindar en les onades sense disseny, i en els estudis que no són Baròmetres, que en general no tenen aquestes variables.

### 8.4 Comparabilitat entre estudis

Els noms de les variables, els codis i la redacció de les preguntes poden canviar d'una onada a l'altra. Abans de comparar:

* feu servir `ceo_list_variables` amb tots els estudis alhora per localitzar la variable equivalent a cadascun;
* comproveu amb `ceo_describe_variables` que els codis signifiquen el mateix;
* llegiu la pregunta al qüestionari de cada estudi;
* tingueu en compte canvis de mètode de recollida (presencial, telefònic, en línia), que afecten especialment la proporció de NS/NC.

### 8.5 Cobertura i qualitat de les dades

* Molts estudis antics i la majoria dels de la "Resta d'estudis de la Generalitat" no tenen microdades.
* Alguns microdades només es publiquen en CSV, sense etiquetes; aleshores només es veuen els codis numèrics, i cal llegir el qüestionari per interpretar-los. Els fitxers Excel no es poden llegir.
* Els PDF escanejats no tenen text extraïble; el servidor ho avisa amb un missatge (`"warning": "No extractable text..."`).
* Les metadades del registre poden tenir errors. Per exemple, el REO 1125 té registrat un final del treball de camp el 14/04/2005 i un inici el 13/02/2025: probablement el final és el 2025. Si una data o una mida de mostra sembla estranya, contrasteu-la amb la fitxa tècnica.

---

## 9. Com informar dels resultats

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

Com que el CEO actualitza els fitxers acumulats, indiqueu quan els vau consultar. Podeu demanar a l'assistent que acompanyi cada xifra d'aquesta informació; ho té indicat a la descripció de les eines, però convé recordar-ho si genereu un informe.

---

## 10. Resolució de problemes

### Missatges `BLOCKED`

Quan una petició no es pot fer, el servidor respon amb un missatge que comença per `BLOCKED` i diu quina eina ho resol. L'assistent normalment ho corregeix sol.

| Missatge | Causa | Solució |
|---|---|---|
| `'xxx' is not a valid REO number or merged dataset` | El número o l'identificador no és vàlid. | Buscar l'estudi amb `ceo_search_studies`, o el fitxer amb `ceo_list_merged_datasets`. |
| `REO nnnn is not in the register` | El número no existeix. | Buscar l'estudi amb `ceo_search_studies`. |
| `'bop_presencial' is a merged dataset, not a study in the register` | S'ha demanat la fitxa o un document d'un fitxer acumulat. | Fer servir el número REO de l'onada (variable `REO`) per llegir-ne el qüestionari. |
| `REO nnnn has no microdata in the register` | L'estudi només té documents. | Fer servir `ceo_read_document`. |
| `REO nnnn has no document 'xxx'. Available: ...` | El document no existeix. | Triar un dels que llista el missatge. |
| `row variable 'ACTITUD_INDEPENDENSIA' does not exist in REO 1169. Similar names: ACTITUD_INDEPENDENCIA.` | El nom està mal escrit o la variable té un altre nom en aquest estudi. | Fer servir el nom suggerit, o buscar-lo amb `ceo_list_variables`. |
| `file_index must be between 1 and n` | S'ha demanat un fitxer que no existeix. | Consultar els fitxers amb `ceo_get_study`. |
| `Microdata format 'xlsx' is not supported` | Els microdades només són en Excel. | Provar un altre `file_index`; si no n'hi ha, no es poden analitzar. |
| `Could not read 'xxx'. Use the form "VAR=1,2; OTHER=3".` | Filtre mal escrit. | Corregir el format (vegeu l'[apartat 5](#filtres-i-exclusions)). |
| `Design variable 'X' is missing for N analysed cases` | S'ha indicat una variable de disseny que no tenen totes les entrevistes. | Fer servir `"auto"` o `"none"`. |
| `No cases remain after filters and exclusions` | Els filtres eliminen tots els casos. | Revisar els codis dels filtres amb `ceo_describe_variables`. |

### Diversos fitxers de microdades

Quan un estudi té diversos fitxers, el servidor tria primer el `.sav` (SPSS), perquè és el que conté les etiquetes. Si voleu un altre fitxer, indiqueu-ne la posició a la llista `microdata` de `ceo_get_study` amb `file_index` (començant per 1). Al REO 1169, `file_index: 2` seria el CSV.

### L'assistent no mostra les eines

* Comproveu que el fitxer de configuració és vàlid (comes, cometes, claus) i que la clau és la que espera el vostre assistent (`mcpServers`, o `servers` a VS Code).
* Feu servir la ruta completa de `Rscript` si cal. A Windows sovint no és al `PATH`.
* Reinicieu l'assistent.
* Executeu `Rscript -e "ceomcp::check()"` en un terminal: si falla, el problema és del servidor o de la connexió, no de l'assistent. Si falta algun paquet, R ho dirà.

### Les consultes tarden o s'encuen

Carregar R i els paquets triga uns segons a l'inici de la sessió. A Codex, augmenteu `startup_timeout_sec`.

El servidor atén les peticions d'una en una: mentre descarrega un fitxer gran o calcula una sèrie llarga, les altres consultes esperen. La primera vegada que s'obre un estudi, en descarrega els microdades (pocs megabytes per als baròmetres). Amb els fitxers acumulats, la descàrrega és més llarga (uns 250 MB per als Baròmetres presencials) i convé fer-la abans amb `Rscript -e "ceomcp::check('bop_presencial')"`. Un cop descarregat, la primera anàlisi d'una variable triga uns segons perquè el servidor llegeix les seves columnes del fitxer; les següents són immediates. Una sèrie completa amb `ceo_trend` triga uns 15 segons.

Si l'assistent talla la crida abans que acabi, augmenteu-ne el temps d'espera (vegeu l'[apartat 3](#3-connectar-lassistent)).

### Les dades d'un estudi han canviat

Els fitxers dels estudis es guarden indefinidament, perquè els documents publicats no solen canviar. Si el CEO en publica una versió corregida, esborreu la carpeta de la memòria cau (la mostra `ceo_loaded_datasets` o `ceomcp::check()`) i el servidor tornarà a descarregar el fitxer. Els fitxers acumulats es comproven automàticament un cop al dia.

---

## 11. Configuració avançada

Totes les opcions són variables d'entorn opcionals.

| Variable | Per defecte | Funció |
|---|---|---|
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | Carpeta on es guarden els fitxers descarregats i el text extret dels PDF. |
| `CEO_MCP_MAX_DATASETS` | `4` | Nombre de fitxers de microdades que es mantenen a la memòria. |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Mida màxima d'una descàrrega. |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Segons que es guarden a la memòria les consultes al registre. |
| `CEO_MCP_MERGED_REFRESH` | `86400` | Segons entre comprovacions de si hi ha una versió nova d'un fitxer acumulat (per defecte, un dia). |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Temps màxim d'espera de les consultes al registre, en segons. |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Temps màxim d'espera de les descàrregues, en segons. |
| `SOCRATA_APP_TOKEN` | cap | Clau d'aplicació del portal de dades obertes, per tenir límits de consulta més alts. |

A la majoria d'assistents, les variables es posen dins la configuració del servidor amb una clau `env`:

```json
{
  "mcpServers": {
    "ceo": {
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"],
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

## 12. Preguntes freqüents

**Funciona amb ChatGPT, Gemini o Copilot, a més de Claude?**
Funciona amb qualsevol assistent que admeti servidors MCP locals: Claude Code, Claude Desktop, Codex (CLI i extensió per a l'editor), Gemini CLI, Cursor, GitHub Copilot a VS Code i altres. Les instruccions de cadascun són a l'[apartat 3](#3-connectar-lassistent).

**Cal saber R?**
Cal tenir R instal·lat, però no cal saber-ne: l'assistent fa les crides. Si en sabeu, podeu fer servir les mateixes funcions als vostres scripts (vegeu l'[apartat 6.12](#612-fer-servir-les-funcions-des-dr)).

**Les xifres coincideixen amb les que publica el CEO?**
Haurien de coincidir quan es fan les mateixes opcions: mateix pes, NS/NC inclosos i mateixa base. Per defecte, els percentatges mantenen els NS/NC, com les taules del CEO. Si trobeu diferències, compareu el bloc `method` amb la nota metodològica de les taules publicades.

**Els fitxers acumulats donen les mateixes xifres que els de cada estudi?**
Per a les onades comprovades (REO 1145, 1167 i 1169), sí, exactament, també els intervals. Tingueu en compte que el CEO pot revisar els fitxers acumulats quan hi afegeix onades.

**Quina diferència hi ha entre analitzar un fitxer acumulat i un d'un sol estudi?**
Cap, per a una sola onada: filtreu per `REO`. L'avantatge del fitxer acumulat és que permet sèries i agregar onades (per exemple, tot un any) en una sola crida.

**Puc fer regressions o models?**
No des de l'assistent: les eines calculen percentatges, taules creuades, mitjanes i sèries. Per a models, des d'R podeu carregar l'estudi amb `ceomcp::load_study()`, llegir les columnes que vulgueu i fer-hi servir `survey::svyglm()` o qualsevol altre paquet.

**Les dades surten del meu ordinador?**
El servidor només descarrega dades públiques del portal de dades obertes de la Generalitat i fa els càlculs localment. Els resultats els rep l'assistent d'IA que feu servir, com qualsevol altra part de la conversa.

**L'assistent pot inventar-se xifres?**
Les xifres que surten de les eines són càlculs reals sobre els microdades. El risc és que l'assistent les resumeixi malament o que doni una xifra sense haver cridat cap eina. Per això cada resultat inclou el bloc `method`: demaneu-li que el mostri si dubteu d'un número.

**Com cito l'eina?**
Citeu sempre l'estudi del CEO (vegeu l'[apartat 9](#9-com-informar-dels-resultats)). Si voleu esmentar l'eina: *ceo-mcp*, https://github.com/jordi-munoz/ceo-mcp.

**On puc informar d'errors o fer suggeriments?**
A la pàgina d'*issues* del repositori: https://github.com/jordi-munoz/ceo-mcp/issues.
