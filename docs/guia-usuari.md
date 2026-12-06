# Guia d'usuari de ceo-mcp

Aquesta guia explica com instal·lar i fer servir `ceo-mcp`, un servidor MCP escrit en R que permet a un assistent d'IA consultar el Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió (CEO) i analitzar-ne els microdades. Funciona amb qualsevol assistent compatible amb el protocol MCP: Claude (Claude Code i Claude Desktop), OpenAI Codex, Gemini CLI, Cursor, GitHub Copilot a VS Code i altres.

Està pensada per a investigadors, estudiants i periodistes que treballen amb enquestes del CEO. Un cop instal·lat, no cal saber programar: les preguntes es fan en llenguatge natural i l'assistent tria les eines. La guia mostra igualment les crides que fa l'assistent per sota, perquè és la manera de saber exactament què s'ha calculat. Si treballeu amb R, també podeu cridar les mateixes funcions directament (vegeu l'[apartat 6.15](#615-fer-servir-les-funcions-des-dr)).

Tots els exemples són reals. Es van obtenir el desembre de 2026 amb els Baròmetres d'Opinió Política (BOP) de 2025 i 2026, l'enquesta longitudinal (panel) i l'Enquesta sobre postveritat i teories conspiratives 2025 (REO 1143). Aquesta guia correspon a la versió 0.3.0. Si repetiu les consultes més endavant, els resultats de les cerques poden canviar perquè el registre s'actualitza; els resultats d'un estudi concret no canvien.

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
* **Documents**: fitxa tècnica, qüestionaris, informes de resultats i taules estadístiques, en PDF i, a vegades, en Excel o CSV.
* **Microdades** anonimitzades, quan n'hi ha: normalment un fitxer SPSS (`.sav`), sovint també un CSV.

A més, el CEO publica [microdades acumulades](https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades): fitxers que reuneixen totes les onades d'una sèrie, com ara tots els Baròmetres presencials des del 2014. No són al registre, però el servidor també hi pot treballar (vegeu l'[apartat 6.5](#65-ceo_list_merged_datasets-les-microdades-acumulades)).

El servidor permet a l'assistent:

* cercar estudis al registre (sense que importin els accents ni la forma exacta de les paraules) i consultar-ne la fitxa completa;
* llegir els documents (PDF, Excel o CSV) o buscar-hi una expressió;
* explorar les variables dels microdades (noms, etiquetes, codis);
* calcular percentatges, taules creuades, mitjanes, índexs i sèries d'onades **ponderades**, amb errors típics, intervals de confiança i proves estadístiques, i amb el detall de com s'han calculat;
* comparar grups o onades amb una prova de la diferència, i seguir les mateixes persones entre onades del panel longitudinal.

Quan el fitxer recull el disseny mostral (com els Baròmetres recents), el servidor el fa servir automàticament per calcular els errors. També reconeix els codis de valor perdut del tipus "Valor perdut per..." (1111, 7777, 8888...) i no els tracta com a respostes, avisa quan una base és massa petita i recorda que la intenció directa de vot no és l'estimació del CEO. Totes les eines són de només lectura: el servidor no modifica res i no necessita cap compte ni clau d'accés.

### Què aporta respecte de les taules publicades

El CEO ja publica taules de resultats de cada baròmetre. El servidor és útil quan voleu alguna cosa que les taules no donen: un creuament que no s'ha publicat, una submostra (per exemple, només els menors de 35 anys), una mitjana per grups, l'evolució d'una pregunta al llarg de deu anys d'onades, o l'interval de confiança d'una xifra.

---

## 2. Instal·lació

Requisits: R 4.1 o posterior. Des d'R:

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp")
```

S'instal·la el paquet `ceomcp` amb les seves dependències (`haven`, `survey`, `httr2`, `pdftools`, `readxl`, `mcptools`, `ellmer`, `jsonlite`, `digest`, `tidyselect`). A Windows, R pot dir que cal instal·lar Rtools: no cal, el paquet és R pur.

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

1. **Trobar l'estudi** amb `ceo_search_studies`, o anar directament a `ceo_get_study` si ja sabeu el número REO. Per a sèries d'onades, `ceo_list_merged_datasets`. Per trobar una pregunta sense saber en quin estudi és, `ceo_search_questions`.
2. **Llegir el qüestionari** amb `ceo_read_document`, per conèixer la redacció exacta de la pregunta.
3. **Localitzar la variable** amb `ceo_list_variables` i veure'n els codis amb `ceo_describe_variables`.
4. **Analitzar** amb `ceo_frequencies`, `ceo_crosstab`, `ceo_summarize` o `ceo_trend`.
5. **Comparar** grups o onades amb `ceo_compare`, o les mateixes persones entre dues onades del panel amb `ceo_panel_change`.

Per a qualsevol pregunta sobre més d'una onada d'una sèrie, feu servir el fitxer acumulat: el CEO l'harmonitza, amb els mateixos noms i codis a totes les onades.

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

Les variables de disseny mostral i d'identificació (`SECCIO_TEORICA`, `ID_RUTA`, `CLUSTER_24`, `ID_ANONIM`...) no es poden fer servir com a filtre ni com a grups: no tenen sentit analític i donen cel·les minúscules. El servidor les fa servir pel seu compte per calcular els errors.

---

## 6. Les eines

Per a cada eina s'indica què fa, els paràmetres principals i un exemple real. Els resultats s'han escurçat on és indicat amb `...`.

### 6.1 `ceo_search_studies`: cercar estudis

La cerca es fa sobre una còpia local del registre sencer (uns 2 MB), que el servidor desa a la memòria cau i renova cada hora. Busca al títol, els objectius, el resum, els descriptors, la col·lecció i el promotor de cada estudi i, als estudis que publiquen microdades SPSS (uns 270), també a les etiquetes de les seves preguntes. A més:

* no distingeix accents ni majúscules: `independencia` troba `independència`;
* reconeix les formes de les paraules: `climàtica` troba `climàtic`, i `conspiració` troba `conspiratives`;
* afegeix sinònims en català, castellà i anglès per a alguns temes: `vivienda` i `housing` troben `habitatge`; `canvi climàtic` troba també `transició energètica`; `BOP` troba `Baròmetre d'Opinió Política`.

Les paraules escrites puntuen més que els sinònims, i els resultats s'ordenen per rellevància. El camp `search.interpreted_as` del resultat mostra com s'ha interpretat la consulta.

**Preguntes dels estudis.** Les descripcions dels òmnibus i dels Baròmetres no diuen tots els temes que pregunten. Per això la cerca també mira les etiquetes de les preguntes, del mateix catàleg que fa servir `ceo_search_questions` (vegeu l'[apartat 6.2](#62-ceo_search_questions-cercar-preguntes-entre-estudis)). Les regles són aquestes:

* **Una pregunta ha de contenir tots els termes de la consulta.** Amb `parlar català` compta «Fins a quin punt considera que sap parlar català?», però no «Ha sentit parlar de l'Oficina Antifrau?».
* **Les preguntes que surten a més d'una quarta part dels estudis no compten.** Són preguntes com el sexe, l'edat, la província, la llengua de l'entrevista o la religió («Amb independència que sigui practicant o no…»).
* **Cada pregunta coincident suma una mica de puntuació, fins a un màxim de cinc preguntes.** Amb cinc preguntes, un estudi suma la meitat del que suma un estudi que porta la paraula al títol.

Cada estudi trobat per les preguntes porta, a `matched_questions`, fins a tres variables d'exemple amb la seva etiqueta. Les etiquetes llargues s'escurcen pel mig, perquè als ítems d'una bateria el tema sol ser al final. El camp `search.question_labels` diu quants estudis del registre tenen preguntes al catàleg i de quan és el catàleg. Si el catàleg no es pot baixar, la cerca es fa només amb les descripcions.

**Consultes alternatives.** La cerca compara paraules, no significats: `racisme` no troba l'"Enquesta sobre les discriminacions a Catalunya", que no fa servir aquesta paraula ni a la descripció ni a les preguntes. Per això l'assistent pot enviar, a més de la consulta, fins a sis reformulacions (`alternative_queries`): sinònims, termes més amplis o més concrets, conceptes relacionats i les sèries d'estudis que solen tractar el tema. Cada consulta es busca per separat i els resultats es combinen: puja l'estudi que troben diverses consultes, i una consulta que troba pocs estudis pesa més que una que en troba molts. Els òmnibus pregunten de gairebé tot, i les alternatives genèriques els troben tots per les preguntes. Per això, quan una consulta troba un estudi només per les preguntes, aquesta coincidència compta una quarta part a l'hora de combinar els resultats. Les alternatives es busquen sense els sinònims del servidor, perquè ja són l'expansió que fa l'assistent. Cada resultat porta `found_by`, amb les consultes que l'han trobat.

**Important:** la cerca per preguntes només arriba als estudis que publiquen microdades SPSS. Els estudis més antics, i els que no en publiquen, es busquen només per la seva descripció. Per tant, que una cerca no trobi res no vol dir que el tema no s'hagi preguntat mai. Per veure totes les preguntes coincidents d'un estudi, feu servir `ceo_search_questions` (vegeu l'[apartat 6.2](#62-ceo_search_questions-cercar-preguntes-entre-estudis)). Per buscar dins dels fitxers acumulats, feu servir `ceo_list_variables` (vegeu l'[apartat 6.6](#66-ceo_list_variables-buscar-variables)).

| Paràmetre | Què fa |
|---|---|
| `query` | Paraules a buscar, en català, castellà o anglès (`"habitatge"`, `"independència"`, `"climate change"`, `"BOP 2025"`). |
| `alternative_queries` | Fins a sis reformulacions de la consulta, que també es busquen (`["discriminació", "xenofòbia", "immigració"]`). Útils per a cerques per tema; no calen per a cerques exactes com `"BOP 2025"`. |
| `collection` | Col·lecció del CEO: Baròmetres, Òmnibus, Sociopolítics, Informes, Valoracions del Govern, Debats, Valors, Metodològic, Longitudinals o Resta d'estudis de la Generalitat. No distingeix accents ni majúscules; `"bop"` equival a Baròmetres i `"resta"` a la darrera. |
| `descriptor` | Àrea temàtica (`"Política"`, `"Salut"`, `"Educació"`). No distingeix accents. Atenció: els estudis registrats des del 2025 no tenen descriptor, i aquest filtre no els troba. |
| `year_from`, `year_to` | Anys del treball de camp, tots dos inclosos. |
| `methodology` | `quantitativa`, `qualitativa` o `mixta`. |
| `has_microdata` | `true` per obtenir només estudis amb microdades descarregables. |
| `ceo_own_only` | `true` per excloure els estudis d'altres departaments de la Generalitat. |
| `promoter` | Part del nom del departament o unitat promotora. |
| `order` | `relevance` (per defecte quan hi ha `query`), `newest` (per defecte sense `query`) o `oldest`, segons la data d'alta al registre. |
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
  "total_matches": 163,
  "studies": [
    {"reo": "1125",
     "title": "Enquesta sobre actituds i preferències envers l'habitatge a Catalunya. 2025",
     "collection": "Sociopolítics", "sample_size": 3274, "has_microdata": true, "score": 6.5,
     "matched_questions": [
       {"variable": "RELACIO_HABITATGE", "label": "10. Actualment, quina és la seva situació pel que fa a l’habitatge? Vostè..."}, ...]},
    {"reo": "1173", "title": "Enquesta sobre percepcions i actituds davant el canvi climàtic. 2026", "score": 1.5,
     "matched_questions": [
       {"variable": "SALIENCY_HABITATGE", "label": "10. De les següents preocupacions que existeixen actualment a Catalunya, quines creu que són les més importants? L’habitatge"}, ...]},
    ...
  ]
}
```

L'enquesta d'habitatge surt primera perquè en parla al títol. Al darrere hi ha estudis que en fan alguna pregunta: el de canvi climàtic, òmnibus i Baròmetres.

La mateixa consulta en castellà, `{"query": "vivienda", "has_microdata": true, "ceo_own_only": true}`, troba els mateixos estudis, i el resultat explica per què:

```json
"search": {
  "mode": "local copy of the register (accent- and word-form-insensitive, with synonyms)",
  "question_labels": {"studies": 268, "built_at": "2026-12-06T16:42:35Z"},
  "matched": "all terms",
  "interpreted_as": [{"term": "vivienda", "also_matches": ["habitatge", "housing", "lloguer", "alquiler"]}]
}
```

**Exemple d'un tema que només surt a les preguntes.** *"Hi ha enquestes que preguntin per l'eutanàsia?"* Cap estudi no en parla a la descripció, però cinc en tenen alguna pregunta:

```json
{"query": "eutanàsia", "limit": 3}
```

```json
"studies": [
  {"reo": "737", "title": "Mesura de les identitats. Anàlisi d'escales de mesura mitjançant una enquesta experimental no representativa. 2013",
   "score": 0.6, "matched_questions": [
     {"variable": "P25_1", "label": "P25. De cada una de les coses següents, digui, per favor, si pensa que sempre es pot justificar … ida d’una persona amb una malaltia incurable (eutanàsia direct"}, ...]},
  {"reo": "1078", "title": "Enquesta sobre valors a Catalunya, 2023", "score": 0.3, "matched_questions": [
     {"variable": "MDBS_EUTANASIA", "label": "50l. Fins a quin punt es poden justificar o no les situacions següents? L’eutanàsia (deixar morir algú que té una malaltia incurable)"}]},
  {"reo": "1011", "title": "Òmnibus de la Generalitat de Catalunya. 2021", "score": 0.3, "matched_questions": [
     {"variable": "SLT_ACORD_REGULACIO_EUTANASIA", "label": "66. Està vostè molt d’acord, d’acord, en desacord o molt en desacord en l’entrada en vigor de la legislació i regulació de l’eutanàsia?"}]}
]
```

**Exemple amb consultes alternatives.** *"Hi ha enquestes sobre racisme?"* Sola, la consulta `racisme` troba l'estudi de 1999 que en parla a la descripció i els que en fan alguna pregunta, però no l'"Enquesta sobre les discriminacions a Catalunya". Amb alternatives:

```json
{"query": "racisme", "alternative_queries": ["discriminació", "xenofòbia", "immigració", "convivència", "diversitat"], "limit": 5}
```

```json
"studies": [
  {"reo": "317", "title": "Els ajuntaments i la immigració. 1999", "score": 1.42, "found_by": ["racisme", "immigració"]},
  {"reo": "1072", "title": "Enquesta sobre convivència i cohesió a Catalunya. 2023", "score": 1.06,
   "found_by": ["racisme", "discriminació", "immigració", "convivència", "diversitat"],
   "matched_questions": [{"variable": "P46_7", "label": "P46g. En quin grau les següents qüestions et generen preocupació? Racisme"}, ...]},
  {"reo": "638", "title": "Percepció dels catalans i catalanes sobre la Immigració. 2010", "score": 0.98,
   "found_by": ["racisme", "xenofòbia", "immigració"], "matched_questions": [...]},
  {"reo": "1010", "title": "Enquesta metodològica i d'actituds sociopolítiques. 2021", "score": 0.83,
   "found_by": ["discriminació", "immigració", "convivència"], "matched_questions": [...]},
  {"reo": "1113", "title": "Enquesta sobre les discriminacions a Catalunya. 2023", "score": 0.81, "found_by": ["discriminació"]}
]
```

`search.queries` diu quants estudis ha trobat cada consulta, comptant-hi els que ha trobat per les preguntes: `racisme`, 63; `discriminació`, 80; `xenofòbia`, 9; `immigració`, 135...

**Exemple sense resultats.** Quan no hi ha cap coincidència, el resultat porta una nota (`note`). La nota recorda que els estudis sense microdades es busquen només per la descripció, i proposa alternatives: termes més amplis, menys filtres o la cerca de variables als fitxers acumulats.

Si la còpia local no es pot descarregar ni llegir, el servidor fa la cerca literal del portal de dades obertes, que sí que distingeix accents i formes de les paraules, i ho indica a `search.mode`.

### 6.2 `ceo_search_questions`: cercar preguntes entre estudis

Busca preguntes pel nom i l'etiqueta de les variables, a tots els estudis indexats alhora, sense saber abans en quin estudi són. La cerca és la mateixa que la de `ceo_search_studies`: no distingeix accents, reconeix les formes de les paraules, afegeix sinònims i accepta consultes alternatives.

**El catàleg es baixa sol.** La cerca es fa sobre un catàleg de les etiquetes dels fitxers SPSS de tots els estudis individuals que en publiquen (268 estudis i unes 70.000 etiquetes). Cada setmana, un procés automàtic del repositori el reconstrueix i el publica a GitHub com un fitxer d'1,2 MB. A la primera cerca, el servidor el baixa i comprova que coincideix amb la seva suma de verificació (SHA-256); després, mira com a màxim una vegada al dia si n'hi ha una versió nova. El resultat de cada cerca diu de quan és el catàleg (`catalogue.published.built_at`).

**Catàleg local, opcional.** Si voleu incloure un estudi publicat després del darrer catàleg, o treballar sense dependre del fitxer de GitHub, podeu indexar estudis vosaltres mateixos, des d'un terminal i amb la mateixa memòria cau que fa servir el servidor (vegeu l'[apartat 11](#11-configuració-avançada)):

```bash
Rscript -e "ceomcp::update_questions(c('1170'))"
```

Aquesta ordre descarrega el fitxer SPSS de cada estudi indicat i n'indexa les etiquetes. Els estudis indexats en local s'afegeixen al catàleg publicat i, si hi són tots dos, té prioritat la versió local. Sense números, `update_questions()` indexa tots els estudis: la primera vegada pot trigar uns quinze minuts i ocupar prop d'1 GB.

Si el catàleg publicat no es pot baixar, la cerca fa servir el catàleg local, si n'hi ha, i ho indica a `catalogue.published_error`; si no n'hi ha cap, l'eina ho diu i proposa `update_questions()`.

**Què hi ha i què no hi ha al catàleg:**

* Les **etiquetes de variable** dels fitxers SPSS, que sovint porten el número i el text de la pregunta. No són la redacció literal del qüestionari: per citar una pregunta, llegiu el qüestionari amb `ceo_read_document`.
* Només **estudis individuals** amb fitxer SPSS. No hi ha els fitxers acumulats (per a aquests, `ceo_list_variables` amb `["all_merged"]`), ni els estudis sense microdades.
* Algunes etiquetes estan **tallades**. En les bateries de preguntes, l'etiqueta sovint només conserva el principi de l'enunciat comú, i les paraules de l'ítem no hi són.

| Paràmetre | Què fa |
|---|---|
| `query` | Paraules a buscar a les etiquetes i als noms de les variables (`"valoració del govern"`, `"lloguer"`). |
| `alternative_queries` | Fins a sis reformulacions, com a `ceo_search_studies`. |
| `reos` | Limita la cerca a aquests estudis. Sense `query`, llista totes les etiquetes indexades dels estudis indicats. |
| `limit`, `offset` | Nombre de resultats (fins a 100) i paginació. |

**Exemple.** *"Quines preguntes sobre el lloguer ha fet el CEO?"*

```json
{"query": "lloguer", "alternative_queries": ["habitatge"], "limit": 3}
```

```json
{
  "source": "SPSS variable labels (not verbatim questionnaire wording)",
  "indexed_studies_in_scope": 5,
  "matched_studies": 5,
  "matched_labels": 106,
  "results": [
    {"reo": "1125",
     "title": "Enquesta sobre actituds i preferències envers l'habitatge a Catalunya. 2025",
     "variable": "PERCENTATGE_INGRESSOS_HABITATGE",
     "label": "11. Quin percentatge dels ingressos mensuals totals de la seva llar (...) dedica al pagament de l’habitatge (lloguer o hipoteca)?",
     "file": ".../REO1125_microdades_anonimitzades.sav", "file_index": 1,
     "found_by": ["lloguer", "habitatge"]},
    ...
  ],
  "next_offset": 3
}
```

Amb un catàleg de prova de cinc estudis, la cerca troba 106 etiquetes en tots cinc; amb el catàleg publicat, en troba moltes més. Cada resultat porta el número REO, la variable i el fitxer (`file_index`), que són els paràmetres que necessiten les eines d'anàlisi. Els recomptes només diuen quantes etiquetes del catàleg coincideixen, no quantes vegades el CEO ha fet la pregunta.

**Sense resultats.** Si no troba res, el resultat porta una nota (`note`) que recorda què cobreix el catàleg i proposa alternatives: altres paraules, la cerca d'estudis i dels seus qüestionaris, o la cerca als fitxers acumulats. Per exemple, `"teories conspiratives"` no troba res a l'enquesta de postveritat (REO 1143), perquè les etiquetes d'aquests ítems estan tallades.

**Rendiment.** La primera cerca de cada sessió, sigui d'estudis o de preguntes, llegeix el catàleg i construeix l'índex. Amb el catàleg sencer, triga uns deu segons, i uns quants més la primera vegada, si cal baixar-lo. Les cerques següents fan servir l'índex en memòria i triguen menys d'un segon; una cerca d'estudis, unes tres dècimes. L'índex es torna a construir sol si el catàleg canvia.

### 6.3 `ceo_get_study`: fitxa completa d'un estudi

Retorna tota la informació del registre per a un o més estudis (fins a 20): treball de camp, univers, mostra, error mostral, cost, objectius, els enllaços a tots els documents i fitxers de microdades i, si n'hi ha, els fitxers acumulats que també contenen l'estudi.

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
    ],
    "in_merged_datasets": [
      {"id": "bop_presencial",
       "title": "Microdades acumulades dels Baròmetres d'Opinió Política realitzats presencialment",
       "filter": "REO=1169"}
    ]
  }]
}
```

`in_merged_datasets` diu que aquesta onada també és al fitxer acumulat `bop_presencial`, i amb quin filtre se selecciona. La informació surt del catàleg de fitxers acumulats del CEO, que pot no estar complet: el REO 1145, per exemple, és al fitxer acumulat però no al catàleg. Si el fitxer acumulat ja s'ha carregat, el servidor també mira directament quines onades conté.

Els noms de la llista `documents` (`fitxa_tecnica`, `questionari_1`, etc.) són els que s'han de fer servir a `ceo_read_document`. En aquest cas, `questionari_1` és el qüestionari en català i `questionari_2` en castellà.

### 6.4 `ceo_read_document`: llegir un document

| Paràmetre | Què fa |
|---|---|
| `reo` | Número de l'estudi. |
| `document` | Quin document (per defecte `questionari_1`). Accepta també `questionari` i `informe`. Pot ser un PDF, un Excel (`.xls`, `.xlsx`) o un CSV. |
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

**Taules en PDF.** El text extret d'un PDF no conserva l'estructura de les taules: en una taula numèrica densa, un valor pot quedar a la fila o la columna equivocada. Per això els resultats dels PDF porten l'avís `tables_warning`. Les xifres s'han de treure dels microdades sempre que n'hi hagi, o de les taules en Excel o CSV quan el CEO les publica (al REO 1169, `taules_estadistiques_2` és un `.xls`). La cerca dins de documents llargs, en canvi, funciona bé per localitzar seccions.

**Taules en Excel o CSV.** Cada full es converteix en pàgines de fins a 60 files, amb les cel·les separades per ` | `. Es llegeixen i es cerquen igual que un PDF.

### 6.5 `ceo_list_merged_datasets`: les microdades acumulades

Llista els fitxers acumulats del CEO, amb l'identificador que cal fer servir a les altres eines. La informació es llegeix del catàleg de dades obertes del CEO ([gp4k-sxxn](https://analisi.transparenciacatalunya.cat/d/gp4k-sxxn)): les onades (números REO), les dates, el mode d'administració, l'univers i si la sèrie és activa. Si el catàleg no respon, el servidor fa servir una llista pròpia.

| Identificador | Fitxer |
|---|---|
| `bop_presencial` | Baròmetre d'Opinió Política, onades presencials des del 2014 |
| `bop_telefonica` | Baròmetre d'Opinió Política, onades telefòniques del 2006 al 2013 |
| `context` | Enquestes de context |
| `vdg_telefonica`, `vdg_presencial`, `vdg_autoadministrada` | Valoració del Govern, segons el mètode de recollida |
| `debats` | Debats |
| `longitudinal` | Enquesta longitudinal (un panel: les mateixes persones a diverses onades) |

L'identificador substitueix el número REO a `ceo_list_variables`, `ceo_describe_variables`, `ceo_frequencies`, `ceo_crosstab`, `ceo_summarize` i `ceo_trend`. Cada entrevista conserva el número REO de la seva onada a la variable `REO`, de manera que es pot filtrar una onada (`"filters": "REO=1169"`) o un any (`"filters": "ANY=2025"`).

Coses a saber:

* **Harmonització.** El CEO harmonitza els fitxers acumulats: les variables tenen el mateix nom i els mateixos codis a totes les onades. Per això són la font recomanada per a qualsevol pregunta sobre més d'una onada. Cal revisar igualment els qüestionaris, perquè la redacció o el mode d'administració poden canviar.
* **Llista d'onades.** El catàleg pot ser incomplet (hi falta el REO 1145 dels Baròmetres presencials). La variable `REO` de cada fitxer és la referència.
* **Mida.** El fitxer dels Baròmetres presencials té 61.838 entrevistes de 34 onades i 1.560 variables, i fa uns 250 MB. El servidor no el carrega sencer: llegeix els noms i les etiquetes de la capçalera, i de les dades només les columnes que necessita cada anàlisi (uns segons la primera vegada; després, a l'instant).
* **Variables buides.** Moltes preguntes només es van fer en algunes onades. Al fitxer dels Baròmetres, el 80 % de les cel·les són buides.
* **Actualitzacions.** El CEO afegeix les onades noves a aquests fitxers. El servidor comprova un cop al dia si n'hi ha una versió nova i, si n'hi ha, la torna a descarregar.
* **Documentació.** No tenen qüestionari propi: cal llegir el de cada onada, amb `ceo_read_document` i el número REO de l'onada. Les guies d'ús dels fitxers acumulats de Valoració del Govern i de l'enquesta longitudinal que enllaça la web del CEO no estaven disponibles quan es va escriure aquesta guia.

### 6.6 `ceo_list_variables`: buscar variables

Llista o cerca les variables dels microdades d'un o més estudis o fitxers acumulats (fins a 10). La primera crida sobre un estudi en descarrega el fitxer.

| Paràmetre | Què fa |
|---|---|
| `reos` | Números REO o identificadors de fitxers acumulats. Amb `["all_merged"]` busca a tots els fitxers acumulats que ja s'hagin descarregat, sense descarregar-ne cap de nou. |
| `search` | Paraules que han d'aparèixer **totes** al nom o a l'etiqueta de la variable. No distingeix accents ni majúscules. |
| `include_value_labels` | `true` per buscar també dins les etiquetes dels valors. |
| `file_index` | Quin fitxer fer servir si n'hi ha diversos (vegeu l'[apartat 10](#10-resolució-de-problemes)). |
| `limit` | Màxim de variables per estudi (per defecte 200). |

El resultat indica també la variable de ponderació detectada, altres variables de pes que hi hagi (`other_weights`), les variables de disseny mostral (`design_variables`), que les eines d'anàlisi fan servir automàticament, i, al panel, la variable que identifica la persona (`panel_id`).

**Buscar una pregunta a tots els fitxers acumulats.** `{"reos": ["all_merged"], "search": "canvi climatic"}` busca a la vegada a tots els fitxers acumulats ja descarregats. Els que encara no s'han descarregat surten a `not_searched`, perquè l'assistent pugui decidir si val la pena descarregar-los (el dels Baròmetres presencials fa uns 250 MB).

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

### 6.7 `ceo_describe_variables`: codis i etiquetes

Mostra, per a cada variable, l'etiqueta, el tipus, les etiquetes dels valors i els valors perduts declarats. Les categories marcades amb `"dk_na": true` són de tipus "no ho sap" o "no contesta". Els codis amb l'etiqueta "Valor perdut per..." porten `missing_type`: `structural` (s'exclouen sempre dels càlculs) o `nonresponse` (es tracten com "no contesta"); vegeu l'[apartat 8.2](#82-no-ho-sap-no-contesta-i-valors-perduts). Per a variables numèriques sense etiquetes, mostra el rang i el nombre de valors diferents. Si un nom no existeix, el resultat el posa a `not_found` i suggereix noms semblants a `similar_names`.

També indica:

* `recoded_version` o `raw_version`: les variables acabades en `_R` són una recodificació, amb categories agrupades, de la variable amb el mateix nom sense sufix (per exemple, `INT_PARLAMENT_VOT` i `INT_PARLAMENT_VOT_R`). Comproveu quina fan servir les taules publicades abans de comparar-hi xifres.
* `vote_intention`: la variable és d'intenció directa de vot (vegeu l'[apartat 8.7](#87-intenció-directa-de-vot-i-estimació-del-ceo)).
* `design_variable`: la variable és de disseny mostral o d'identificació i no es pot fer servir com a filtre ni com a grup.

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

* A `IDEOL_0_10` només tenen etiqueta els extrems de l'escala (0 i 10) i els codis 98 i 99. Els valors de l'1 al 9 també existeixen, però no tenen etiqueta. Si calculeu una mitjana, cal treure el 98 i el 99, o la mitjana quedarà disparada cap amunt. `ceo_summarize` ho fa per defecte, i es nega a calcular la mitjana si en queda algun.
* `PONDERA` val 1 per a tots els casos en aquest estudi. Per tant, els resultats ponderats i sense ponderar coincideixen. Vegeu l'[apartat 8.1](#81-ponderació).

### 6.8 `ceo_frequencies`: percentatges

Calcula la distribució ponderada d'una variable, amb l'error típic, l'interval de confiança, l'efecte de disseny i la n efectiva de cada percentatge.

| Paràmetre | Què fa |
|---|---|
| `reo`, `variable` | Estudi (o fitxer acumulat) i variable. |
| `weight` | `"auto"` (per defecte) busca la variable de ponderació; `"none"` calcula sense ponderar; o el nom d'una variable concreta. |
| `filters` | Manté només els casos amb aquests codis (vegeu l'[apartat 5](#filtres-i-exclusions)). |
| `drop_dk_na` | `true` per excloure les categories "no ho sap" / "no contesta", i els codis "Valor perdut per..." de no-resposta. Per defecte `false`. |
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
   "deff": 1.084, "n_effective": 1725.1, "n_unweighted": 869, "n_weighted": 869},
  {"code": 2, "label": "No", "percent": 53.53, "se": 1.2, "ci_low": 51.15, "ci_high": 55.89,
   "deff": 1.084, "n_effective": 1725.1, "n_unweighted": 1001, "n_weighted": 1001}
]
```

| Resposta | % | Error típic | IC 95 % | n |
|---|---|---|---|---|
| Sí | 46,5 | 1,20 | 44,1 – 48,9 | 869 |
| No | 53,5 | 1,20 | 51,2 – 55,9 | 1.001 |

`n_effective` és la base (1.870) dividida per l'efecte de disseny: la mida d'una mostra aleatòria simple que donaria la mateixa precisió.

El bloc `method` del resultat documenta el pes, l'exclusió i el disseny:

```json
"method": {
  "reo": "1169",
  "weight": "PONDERA",
  "weight_detection": "automatic, by name (heuristic: check the technical sheet if in doubt)",
  "rows_in_file": 2000,
  "excluded": [{
    "variable": "ACTITUD_INDEPENDENCIA",
    "reason": "don't know / no answer",
    "codes": [98, 99],
    "labels": ["No ho sap", "No contesta"],
    "n": 130
  }],
  "dk_na_dropped": true,
  "declared_missing_kept": false,
  "base_unweighted": 1870,
  "base_weighted": 1870,
  "design": "clusters: SECCIO_TEORICA; strata: CLUSTER_24",
  "variance": "Taylor linearisation (R survey 4.5)",
  "small_base_rule": "Estimates on bases under 50 cases are flagged low_base; under 10 they are suppressed. ...",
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

**Bases petites.** Quan la base d'un percentatge és inferior a 50 entrevistes, el resultat porta `"low_base": true`; per sota de 10, el percentatge i l'interval se suprimeixen i en el seu lloc hi ha `suppressed`. Els recomptes es mantenen. Els llindars es poden canviar (vegeu l'[apartat 11](#11-configuració-avançada)).

**Intenció de vot.** Si la variable és d'intenció directa de vot, el resultat porta un bloc `vote_intention` que avisa que no és l'estimació del CEO i indica on trobar-la (vegeu l'[apartat 8.7](#87-intenció-directa-de-vot-i-estimació-del-ceo)).

### 6.9 `ceo_crosstab`: taula creuada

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

**Bases i n efectiva per columna.** Per província (`"column": "PROVINCIA"`, sense NS/NC), les bases són 1.419 (Barcelona), 159 (Girona), 109 (Lleida) i 183 (Tarragona). El "Sí" a Lleida és del 67,9 %, però amb una n efectiva de només 69 l'interval va del 52,1 al 80,4 %. Cada cel·la porta la seva `n_effective`, i les columnes amb menys de 50 casos es marquen amb `low_base`. Per comparar dues columnes, feu servir `ceo_compare` (apartat 6.12) en lloc de mirar si els intervals se solapen.

### 6.10 `ceo_summarize`: mitjanes

Calcula la mitjana ponderada d'una variable numèrica (per exemple, una escala de 0 a 10), amb l'error típic, l'interval de confiança, l'efecte de disseny i la n efectiva, en total o per grups. Si s'indiquen grups, fa una prova de Wald de si totes les mitjanes són iguals. També pot calcular la mitjana d'un índex fet amb diversos ítems.

| Paràmetre | Què fa |
|---|---|
| `variable` | Variable numèrica. Amb `index_variables`, el nom que es dona a l'índex. |
| `by` | Variable de grups (opcional). Se'n poden posar fins a tres separades per comes (`"SEXE,EDAT_GR"`): els grups són les combinacions. |
| `index_variables` | Variables que es fan servir per construir un índex per persona (com a mínim dues, en escales comparables). |
| `index_reverse` | Variables de l'índex que van en sentit contrari i s'inverteixen dins de la seva escala abans de fer la mitjana. |
| `index_min_valid` | Nombre de respostes vàlides que cal tenir per obtenir l'índex (per defecte, totes). |
| `drop_dk_na` | Aquí és `true` per defecte, a diferència de les altres eines. |

**La mitjana es nega a fer-se amb codis que no són respostes.** Si després de les exclusions queden codis "no ho sap", codis "Valor perdut per..." o valors fora de l'escala etiquetada, l'eina no calcula la mitjana i diu quins codis cal excloure. Per exemple, a l'enquesta longitudinal, amb `"drop_dk_na": false`:

```
BLOCKED: The mean of 'CAT_0_10' would include codes that are not answers on its scale: 7777 (Valor perdut per omissió de resposta). Exclude them with drop_dk_na=true or exclude_codes="CAT_0_10=7777".
```

Abans d'aquesta protecció, aquesta mitjana sortia de més de 100 en una escala de 0 a 10. Amb les opcions per defecte és 6,18.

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

**Exemple amb dues variables de grup.** *"I per sexe i edat alhora?"*

```json
{"reo": "1169", "variable": "IDEOL_0_10", "by": "SEXE,EDAT_GR"}
```

| Grup | Mitjana | IC 95 % | n |
|---|---|---|---|
| Masculí · De 18 a 24 anys | 4,76 | 4,39 – 5,13 | 92 |
| Masculí · Més de 64 anys | 4,22 | 3,99 – 4,44 | 234 |
| Femení · De 18 a 24 anys | 3,99 | 3,52 – 4,46 | 86 |
| Femení · Més de 64 anys | 4,21 | 4,03 – 4,39 | 283 |
| ... | | | |

Són 10 grups. Cada un porta `codes` (els codis de cada variable) i una etiqueta combinada. La prova conjunta no troba diferències (p = 0,29). Fixeu-vos que els grups de joves tenen menys de 100 casos: els intervals són amples.

**Exemple d'índex.** *"Fes un índex de creença en les teories conspiratives tecnològiques de l'enquesta de postveritat (REO 1143) i compara'l per sexe."*

```json
{"reo": "1143", "variable": "INDEX_CONSP",
 "index_variables": ["CONSP_TECNO_CLIMA", "CONSP_TECNO_ET", "CONSP_TECNO_AVANÇADA"],
 "index_min_valid": 2, "by": "SEXE"}
```

Cada ítem va de l'1 ("completament falsa") al 7 ("completament certa"), i el 4 és "no ho sé / no puc decidir". Per a cada persona, el servidor treu dels ítems els seus codis perduts i de "no ho sé", i fa la mitjana dels que queden; amb `index_min_valid: 2`, qui té menys de dos ítems vàlids queda fora. Resultat: mitjana 3,63 (IC 95 %: 3,56 – 3,71; n = 3.607), sense diferències per sexe (homes 3,63, dones 3,63; p = 0,93). El bloc `method.index` documenta els ítems, l'escala de cadascun, quantes respostes vàlides té i si s'ha invertit.

### 6.11 `ceo_trend`: una pregunta onada a onada

Calcula la distribució d'una variable a cada onada d'un fitxer acumulat. Per a cada onada dona el número REO, el títol de l'estudi i les dates del treball de camp (`fieldwork_start`, `fieldwork_end`), el número de baròmetre, l'any i el mes, la base, el disseny i el percentatge i l'interval de confiança de cada categoria. El títol i les dates surten de la còpia local del registre; si encara no n'hi ha cap (per exemple, si no s'ha fet cap cerca), no hi són, però hi ha l'any i el mes quan el fitxer els porta. Cada onada s'estima amb el seu propi disseny. Les onades del fitxer en què no es va fer la pregunta apareixen a part, a `waves_without_data`; això inclou les onades on tothom té el codi "Valor perdut per no realització de la pregunta".

Per saber si un canvi entre onades és significatiu, no mireu si els intervals se solapen: feu servir `ceo_compare` amb `"by": "REO"` (apartat 6.12). A l'enquesta longitudinal, les onades comparteixen persones; el resultat ho recorda amb `method.panel_note`, i `ceo_panel_change` (apartat 6.13) compara les mateixes persones.

Accepta els mateixos paràmetres que `ceo_frequencies`, i `wave` si les onades s'identifiquen amb una variable diferent de `REO`. Un filtre sobre la variable d'onada tria les onades: amb `"filters": "REO=1145,1167,1169"` la tendència només té aquestes tres. Els altres filtres s'apliquen dins de cada onada.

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
    {"wave": 1169, "study": "Baròmetre d'Opinió Política. 2a onada 2026",
     "fieldwork_start": "2026-09-01", "fieldwork_end": "2026-10-05",
     "bop_num": 65, "any": 2026, "mes": 9, "n_unweighted": 1870, "n_weighted": 1870,
     "percent": [46.47, 53.53], "ci_low": [44.11, 51.15], "ci_high": [48.85, 55.89],
     "design": "clusters: SECCIO_TEORICA; strata: CLUSTER_24; within each wave (REO)"}
  ],
  "waves_without_data": [746, 758],
  "source_note": "Font: Centre d'Estudis d'Opinió (CEO), fitxer acumulat bop_presencial (...). Càlcul propi a partir de les microdades: ponderat amb PONDERA; n = ... per onada; intervals de confiança del 95%. No són xifres oficials del CEO."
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

### 6.12 `ceo_compare`: diferències entre grups o entre onades

Compara un percentatge o una mitjana entre els grups d'una variable, o entre les onades d'un fitxer acumulat, i fa una prova de la diferència. Per a cada grup dona l'estimació amb l'interval, i per a cada grup respecte del de referència, la diferència, l'error típic, l'interval i el valor p. Tot es calcula amb un sol disseny, de manera que es té en compte la covariància entre grups quan n'hi ha (per exemple, entre onades del panel).

| Paràmetre | Què fa |
|---|---|
| `variable` | Variable que es compara. |
| `by` | Variable de grups (`"SEXE"`), o `"REO"` per comparar onades d'un fitxer acumulat. |
| `statistic` | `proportion` (per defecte): el percentatge de les categories de `codes`. `mean`: la mitjana. |
| `codes` | Per a percentatges, les categories que es compten (`"1"`, o `"1,2"` per sumar-ne dues). |
| `groups` | Només aquests codis de `by` (`"1093,1151"`). |
| `reference` | Codi del grup de referència (per defecte, el primer). |

Accepta també els paràmetres de `ceo_frequencies`. Amb percentatges, `drop_dk_na` és `false` per defecte; amb mitjanes, `true`.

**Exemple.** *"Al REO 1169, homes i dones donen el mateix suport a la independència, sense NS/NC?"*

```json
{"reo": "1169", "variable": "ACTITUD_INDEPENDENCIA", "by": "SEXE", "codes": "1", "drop_dk_na": true}
```

```json
"groups": [
  {"code": 1, "label": "Masculí", "estimate": 47.84, "ci_low": 44.53, "ci_high": 51.15, "n_unweighted": 903},
  {"code": 2, "label": "Femení", "estimate": 45.19, "ci_low": 41.88, "ci_high": 48.5, "n_unweighted": 967}
],
"differences": [
  {"group": 2, "reference": 1, "difference": -2.65, "se": 2.35, "ci_low": -7.29, "ci_high": 1.99, "p_value": 0.2614}
]
```

Les dones diuen "Sí" 2,7 punts menys que els homes, però la diferència no és significativa (p = 0,26; l'interval de la diferència inclou el zero). Amb més de dos grups, el resultat afegeix una prova conjunta (`equal_groups_test`): per edats (`"by": "EDAT_GR"`), p = 0,10.

**Exemple entre onades del panel.** *"Ha canviat la valoració de l'efecte de la immigració sobre l'economia entre les onades de l'enquesta longitudinal?"*

```json
{"reo": "longitudinal", "variable": "IMMIGRACIO_ECONOMIA_0_10", "by": "REO", "statistic": "mean"}
```

| Onada (REO) | Mitjana | IC 95 % | Diferència amb 1093 | IC 95 % de la diferència | p |
|---|---|---|---|---|---|
| 1093 | 6,45 | 6,37 – 6,54 | | | |
| 1118 | 6,42 | 6,32 – 6,52 | −0,03 | −0,16 – 0,10 | 0,62 |
| 1151 | 6,25 | 6,16 – 6,35 | −0,20 | −0,31 – −0,09 | < 0,001 |

Com que moltes persones responen a més d'una onada, la persona és el conglomerat (`method.design`), i `method.comparison` ho explica. Si les onades s'haguessin tractat com a mostres independents, l'error típic de la diferència entre 1093 i 1151 seria d'uns 0,064 en lloc de 0,055.

### 6.13 `ceo_panel_change`: les mateixes persones entre dues onades

L'enquesta longitudinal és un panel: `ID_ANONIM` identifica la mateixa persona a les diferents onades (11.069 persones en 20.396 entrevistes, en tres onades). `ceo_panel_change` compara les respostes de les persones que van contestar a les dues onades indicades.

| Paràmetre | Què fa |
|---|---|
| `reo` | El fitxer acumulat del panel (`"longitudinal"`). |
| `variable` | Variable que es compara. |
| `wave_from`, `wave_to` | Onada inicial i final (números REO). |
| `statistic` | `auto` (per defecte): mitjana per a escales amples (més de set valors, com 0-10) i categories per a la resta. També `mean` o `categories`. |
| `filters` | S'apliquen a l'entrevista de l'onada final. |
| `weight`, `drop_dk_na`, `exclude_codes`... | Com a `ceo_frequencies`. |

**Exemple de mitjana.** *"Entre la primera i la tercera onada, ha canviat l'opinió de les mateixes persones sobre l'efecte econòmic de la immigració?"*

```json
{"reo": "longitudinal", "variable": "IMMIGRACIO_ECONOMIA_0_10", "wave_from": "1093", "wave_to": "1151"}
```

```json
"sample": {
  "respondents_in_wave_from": 6813, "respondents_in_wave_to": 6706,
  "in_both_waves": 3757, "with_valid_answers_in_both": 3730
},
"mean_change": {
  "mean_from": 6.4389, "mean_to": 6.3072, "change": -0.1316,
  "se": 0.0649, "ci_low": -0.2589, "ci_high": -0.0044, "p_value": 0.04253
}
```

Les 3.730 persones amb resposta vàlida a les dues onades baixen de mitjana 0,13 punts (p = 0,04). El resultat de `ceo_compare` amb totes les entrevistes de cada onada era una baixada de 0,20: no són la mateixa xifra perquè aquí només hi ha les persones que continuen al panel.

**Exemple de categories.** Amb una variable de quatre categories, com `POSSIBILITAT_FRENAR_CANVI_CLIMATIC` (si som a temps de frenar el canvi climàtic), el resultat dona, per a cada categoria, el percentatge a cada onada i el canvi en punts amb el seu interval, i una taula de transicions: de les persones que eren a cada categoria a la primera onada, on són a la segona. Entre les onades 1093 i 1151 cap canvi és significatiu; el més gran és el de "Segur que ja no hi som a temps", que passa del 4,1 % al 5,4 % (interval del canvi: −0,1 a 2,6 punts).

**Pes.** Si el fitxer té un pes de panel, es fa servir. L'enquesta longitudinal no en té, i el servidor fa servir el pes de l'onada final i ho diu a `method.weight_note`: aquest pes no corregeix el desgast del panel, de manera que les xifres descriuen les persones que hi continuen, no tota la població.

### 6.14 `ceo_loaded_datasets`: fitxers carregats

Mostra els fitxers de microdades que hi ha a la memòria en aquest moment, quantes columnes se n'han llegit i la carpeta de la memòria cau. Per defecte el servidor en manté 4 alhora; quan se n'obre un cinquè, descarta el que fa més temps que no s'ha fet servir (es torna a carregar des del disc sense descarregar-lo).

### 6.15 Fer servir les funcions des d'R

Les funcions del paquet també es poden cridar des d'R, sense cap assistent:

```r
library(ceomcp)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_crosstab(ds, "ACTITUD_INDEPENDENCIA", "SEXE", drop_dk_na = TRUE, filters = "EDAT_GR=1,2")
svy_mean(ds, "IDEOL_0_10", by = "SEXE,EDAT_GR")
svy_compare(ds, "ACTITUD_INDEPENDENCIA", "SEXE", codes = 1, drop_dk_na = TRUE)

bop <- load_study("bop_presencial")
svy_trend(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_frequencies(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE, filters = "ANY=2025")

panel <- load_study("longitudinal")
svy_panel_change(panel, "IMMIGRACIO_ECONOMIA_0_10", 1093, 1151)
svy_compare(panel, "IMMIGRACIO_ECONOMIA_0_10", "REO", statistic = "mean")
svy_mean(panel, index = list(variables = c("VAR1", "VAR2"), min_valid = 1))
```

Les columnes llegides es guarden a `ds$loaded`, amb les etiquetes de variables i valors de `haven`, i les podeu analitzar amb qualsevol altre paquet d'R. Per llegir-ne més: `ceomcp:::ds_frame(ds, c("VAR1", "VAR2"))`.

---

## 7. Exemples complets

### 7.1 Evolució d'una pregunta entre onades

**Pregunta:** *"Ha canviat el suport a la independència entre les darreres onades del Baròmetre, sense comptar els que no saben o no contesten?"*

Hi ha dues maneres de fer-ho:

* **Amb el fitxer acumulat** (recomanat): una sola crida a `ceo_trend` amb `"reo": "bop_presencial"` dona totes les onades (vegeu l'[apartat 6.11](#611-ceo_trend-una-pregunta-onada-a-onada)).
* **Amb els fitxers de cada estudi**: `ceo_list_variables` amb `{"reos": ["1145", "1167", "1169"], "search": "estat independent"}` per comprovar que la variable existeix a tots tres, i després `ceo_frequencies` a cada estudi.

Les dues vies donen exactament els mateixos percentatges. Les tres darreres onades:

| Onada | REO | Treball de camp | % Sí | IC 95 % | Base (n) |
|---|---|---|---|---|---|
| 3a onada 2025 | 1145 | 13/10 – 11/11/2025 | 42,8 | 40,2 – 45,3 | 1.841 |
| 1a onada 2026 | 1167 | 21/05 – 25/05/2026 | 47,1 | 44,8 – 49,4 | 1.911 |
| 2a onada 2026 | 1169 | 01/09 – 05/10/2026 | 46,5 | 44,1 – 48,9 | 1.870 |

Abans de comparar onades, cal comprovar al qüestionari de cada estudi que la pregunta i les opcions de resposta són les mateixes. Aquí el nom de la variable es manté, però el número de pregunta canvia (39, 32 i 36): la pregunta ocupa un lloc diferent al qüestionari, i les preguntes prèvies poden ser diferents.

Per saber si un canvi és més gran que l'error mostral, feu servir `ceo_compare` amb el fitxer acumulat:

```json
{"reo": "bop_presencial", "variable": "ACTITUD_INDEPENDENCIA", "by": "REO", "codes": "1",
 "drop_dk_na": true, "groups": "1145,1167,1169"}
```

El resultat dona la diferència de cada onada respecte de la 1145, amb el seu interval i el valor p. A mà, el càlcul seria aquest: els intervals donen un error típic d'uns 1,2-1,3 punts per onada, de manera que l'error típic de la diferència entre dues onades independents és d'uns 1,8 punts, i el marge al 95 %, d'uns ±3,5 punts. La pujada entre la 3a onada de 2025 i la 1a de 2026 (4,3 punts) el supera; la diferència entre les dues onades de 2026 (0,6 punts) no. Que dos intervals se solapin una mica, com aquí els de 2025 i la 1a onada de 2026, no vol dir que la diferència no sigui significativa: per això és millor la prova.

Per tenir més precisió en un període, es poden ajuntar onades. Tot el 2025 junt (tres onades):

```json
{"reo": "bop_presencial", "variable": "ACTITUD_INDEPENDENCIA", "drop_dk_na": true, "filters": "ANY=2025"}
```

dona un 42,5 % de "Sí" (IC 95 %: 41,0 – 44,0), amb conglomerats i estrats definits dins de cada onada.

### 7.2 Del qüestionari a la taula

**Pregunta:** *"Al darrer baròmetre, com valoren Salvador Illa per edats?"*

1. `ceo_list_variables` amb `{"reos": ["1169"], "search": "valoracio"}` troba 14 variables de valoració de líders, entre les quals `VAL_S_ILLA_0_10` ("49d. Valoració de l'actuació política de líders polítics: Salvador Illa").
2. `ceo_describe_variables` mostra quins codis són "no ho sap" o "no contesta" (`dk_na`) i si hi ha codis especials, per exemple per a qui no coneix el líder.
3. `ceo_read_document` amb `{"reo": "1169", "search": "Salvador Illa"}` mostra com es formula la pregunta i com es tracta qui no coneix el líder.
4. `ceo_summarize` amb `{"reo": "1169", "variable": "VAL_S_ILLA_0_10", "by": "EDAT_GR"}` dona la mitjana per grups d'edat i diu si les diferències són significatives.

El pas 2 és el que més importa. El servidor reconeix com a NS/NC etiquetes com "no ho sap", "no contesta", "no el coneix", "no ho sabria dir" o "prefereixo no contestar". Si n'hi ha alguna altra, no l'exclourà automàticament i caldrà afegir-la a `exclude_codes`. Si queda algun codi fora de l'escala de 0 a 10, `ceo_summarize` no calcularà la mitjana i dirà quin és.

### 7.3 Una submostra territorial

**Pregunta:** *"Quina és la distribució de preferències sobre la relació entre Catalunya i Espanya a la província de Girona?"*

1. `ceo_list_variables` amb `{"reos": ["1169"], "search": "provincia"}` troba `PROVINCIA`.
2. `ceo_describe_variables` amb `{"reo": "1169", "variables": ["PROVINCIA"]}` dona el codi de Girona.
3. `ceo_frequencies` amb `{"reo": "1169", "variable": "RELACIONS_CAT_ESP", "filters": "PROVINCIA=<codi>"}`.

Amb una mostra total de 2.000 casos, la submostra d'una província petita pot tenir només uns quants centenars de casos (al REO 1169, 109 a Lleida). Mireu sempre `base_unweighted`, `n_effective` i l'amplada dels intervals abans d'interpretar el resultat; el servidor marca amb `low_base` les estimacions de menys de 50 casos i suprimeix les de menys de 10. Per guanyar precisió, podeu fer la mateixa consulta amb el fitxer acumulat i diverses onades (`"filters": "PROVINCIA=<codi>; ANY=2025,2026"`).

### 7.4 Estudis sense microdades

Molts estudis, sobretot els antics i els de la col·lecció "Resta d'estudis de la Generalitat", només tenen documents. Per exemple, l'*Enquesta d'inserció laboral dels titulats i titulades de les universitats catalanes. 2026* (REO 1170) té 24.091 entrevistes, però no té microdades al registre. Si demaneu una anàlisi d'aquest estudi, el servidor respon:

```
BLOCKED: REO 1170 has no microdata in the register. Available documents: fitxa_tecnica, questionari_1, informe_resultats_1, taules_estadistiques_1. Use ceo_read_document instead.
```

En aquests casos, l'assistent pot llegir l'informe de resultats o les taules estadístiques amb `ceo_read_document`. Si les taules són en Excel o CSV, és millor llegir aquestes que el PDF. Tingueu en compte que les dades que només surten en un gràfic d'un informe no es poden llegir: el text extret del PDF no les conté.

---

## 8. Qüestions metodològiques

### 8.1 Ponderació

Amb `weight="auto"`, el servidor busca una variable de ponderació pel nom (`PONDERA`, `PONDERACIO`, `WEIGHT`, etc.) i, si no en troba cap, per l'etiqueta ("coeficient de ponderació"...). Els noms ambigus `PES`, `PESO` i `FACTOR` només compten si l'etiqueta parla de ponderació: en una enquesta de salut, `PES` pot ser el pes corporal. Només accepta variables numèriques, sense etiquetes de valor i sense valors negatius. Si no en troba cap, calcula sense ponderar, i el bloc `method` ho indica amb `"weight": "none (unweighted)"`.

El bloc `method` diu com s'ha triat el pes (`weight_detection`) i, si n'hi ha més d'un de possible, quins altres hi ha (`weight_alternatives`). Per exemple, l'enquesta longitudinal i el REO 1143 tenen `PONDERA`, `PONDERA_ENLINIA` (només per a les respostes en línia) i `PONDERA_ELECTOR` (només per als majors de 18 anys amb ciutadania espanyola); el servidor tria `PONDERA` i llista les altres dues. La detecció és una heurística: si dubteu, contrasteu-la amb la fitxa tècnica.

Podeu forçar una variable concreta (`"weight": "PES_ALTRE"`) o desactivar la ponderació (`"weight": "none"`).

Que el servidor trobi una variable de ponderació no vol dir que la mostra estigui ponderada. Als BOP de 2026, `PONDERA` val 1 per a tothom; els resultats ponderats i sense ponderar són idèntics. Per comprovar-ho en qualsevol estudi, mireu el rang de la variable de pes amb `ceo_describe_variables`, o compareu `base_unweighted` i `base_weighted` al bloc `method`.

### 8.2 "No ho sap", "no contesta" i valors perduts

| Tipus | Exemple | Tractament per defecte |
|---|---|---|
| Valors perduts del sistema | Cel·les buides | S'exclouen sempre. |
| Valors declarats perduts al fitxer SPSS | Codis marcats com a *missing* a SPSS | S'exclouen. Es mantenen amb `keep_declared_missing: true`. |
| Categories "no ho sap" / "no contesta" | Codis 98 i 99 als BOP | Percentatges, taules i sèries: **es mantenen**, com a les taules del CEO. Mitjanes: **s'exclouen**. Es controla amb `drop_dk_na`. |
| "Valor perdut per..." estructurals | 2222 (pregunta no feta), 3333 (informació no recuperable), 4444 (mode d'administració), 5555 (error tècnic), 8888 (filtre) | S'exclouen **sempre**. |
| "Valor perdut per..." de no-resposta | 1111 (resposta no classificable), 7777 (omissió de resposta), 9999 (prefereixo no contestar) | Com "no contesta": es controla amb `drop_dk_na`. |

El servidor reconeix les categories NS/NC per l'etiqueta ("no ho sap", "no contesta", "NS/NC", "no ho sabria dir", "no el coneix", "prefereixo no contestar", "no sabe", "don't know", etc.). `ceo_describe_variables` mostra quines ha reconegut (`"dk_na": true`). Si n'hi ha alguna altra que vulgueu excloure, afegiu-la amb `exclude_codes`.

**Els codis "Valor perdut per...".** Els estudis autoadministrats i l'enquesta longitudinal fan servir codis com 7777 o 8888 amb una etiqueta que comença per "Valor perdut per...", però no els declaren com a perduts al fitxer SPSS. Si es tractessin com a respostes, una mitjana en una escala de 0 a 10 sortiria de més de 100. El servidor els reconeix per l'etiqueta, no pel número, perquè els mateixos números són codis vàlids en altres variables (1111 i 4444 són ocupacions; 8001, un municipi). També apareixen amb signe negatiu (−7777) en algunes variables, i es tracten igual. Una etiqueta "Valor perdut per..." que el servidor no conegui es tracta com a estructural, és a dir, s'exclou.

**Mitjanes.** Si, després de les exclusions, una mitjana inclouria codis que no són respostes de l'escala (NS/NC, "Valor perdut per..." o valors fora de l'escala etiquetada), `ceo_summarize` no la calcula i diu quins codis cal excloure.

**Un "no ho sé" dins de l'escala.** Al REO 1143, el codi 4 d'una escala de l'1 al 7 és "No ho sé / no puc decidir". El servidor el reconeix com a NS/NC: als percentatges es manté (tret que es demani `drop_dk_na`), i a les mitjanes s'exclou.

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
* en els fitxers acumulats, els conglomerats i els estrats es defineixen dins de cada onada, perquè cada onada és una mostra independent;
* a l'enquesta longitudinal, que és un panel, quan una anàlisi ajunta diverses onades la persona (`ID_ANONIM`) és el conglomerat, perquè les respostes d'una mateixa persona a diferents onades no són independents. Dins d'una sola onada, el panel no té variables de disseny i es tracta com una mostra aleatòria simple ponderada;
* quan s'ha de fer servir `ID_RUTA` com a conglomerat perquè falta `SECCIO_TEORICA`, el bloc `method` avisa (`design_note`) que les rutes són dins de les seccions i que l'error probablement queda curt.

Els errors es calculen per linealització de Taylor amb el paquet `survey` d'R. Els intervals dels percentatges són logit, que no surten mai de l'interval 0-100. Les taules creuades fan servir la correcció de Rao-Scott, i la comparació de mitjanes, una prova de Wald. L'efecte de disseny es calcula respecte d'una mostra aleatòria simple amb el mateix nombre de casos.

Quan només es poden fer servir els pesos, l'error real és probablement més gran que el que s'obté. Les onades de 2019 i 2020 en donen una idea: amb seccions però sense estrats, l'efecte de disseny és d'aproximadament 2. Interpreteu amb prudència les diferències que just superen el llindar en les onades sense disseny, i en els estudis que no són Baròmetres, que en general no tenen aquestes variables.

### 8.4 Comparabilitat entre estudis

Els fitxers acumulats estan harmonitzats pel CEO: mateixos noms i mateixos codis a totes les onades. Per a sèries, feu-los servir. Entre fitxers d'estudis individuals, en canvi, els noms de les variables, els codis i la redacció de les preguntes poden canviar d'una onada a l'altra. Abans de comparar:

* feu servir `ceo_list_variables` amb tots els estudis alhora per localitzar la variable equivalent a cadascun;
* comproveu amb `ceo_describe_variables` que els codis signifiquen el mateix;
* llegiu la pregunta al qüestionari de cada estudi;
* tingueu en compte canvis de mètode de recollida (presencial, telefònic, en línia), que afecten especialment la proporció de NS/NC;
* per dir si dues xifres són diferents, feu servir `ceo_compare`: que dos intervals se solapin no vol dir que la diferència no sigui significativa.

### 8.5 Cobertura i qualitat de les dades

* Molts estudis antics i la majoria dels de la "Resta d'estudis de la Generalitat" no tenen microdades.
* Alguns microdades només es publiquen en CSV, sense etiquetes; aleshores només es veuen els codis numèrics, i cal llegir el qüestionari per interpretar-los. Els microdades en Excel no es poden analitzar (les taules estadístiques en Excel sí que es poden llegir amb `ceo_read_document`).
* Les etiquetes de variable de l'SPSS es tallen als 255 caràcters. Si l'etiqueta comença amb l'enunciat d'una bateria, el text de l'ítem es pot perdre (al REO 1143, `CONSP_TECNO_ET` acaba a "...Els governs amaguen proves de contacte amb"). Llegiu el qüestionari.
* El catàleg de fitxers acumulats pot no tenir totes les onades (hi falta el REO 1145 dels Baròmetres presencials), i a l'acumulat longitudinal la variable `REO` no té etiqueta per a l'onada 1151.
* Els PDF escanejats no tenen text extraïble; el servidor ho avisa amb un missatge (`"warning": "No extractable text..."`).
* Les metadades del registre poden tenir errors. Per exemple, el REO 1125 té registrat un final del treball de camp el 14/04/2005 i un inici el 13/02/2025: probablement el final és el 2025. Si una data o una mida de mostra sembla estranya, contrasteu-la amb la fitxa tècnica.

---

### 8.6 Bases petites

Una estimació feta amb pocs casos té un interval ample i és poc fiable. Per defecte:

* per sota de 50 casos (base sense ponderar), l'estimació porta `"low_base": true`;
* per sota de 10 casos, el percentatge o la mitjana se suprimeixen, i en el seu lloc hi ha `suppressed`;
* totes les estimacions porten la `n_effective`, la base dividida per l'efecte de disseny.

La base és la del percentatge: la columna en una taula per columnes, el grup en una mitjana per grups, l'onada en una sèrie. Els llindars es canvien amb `CEO_MCP_MIN_BASE` i `CEO_MCP_SUPPRESS_BASE` (apartat 11).

### 8.7 Intenció directa de vot i estimació del CEO

Les microdades donen la **intenció directa** de vot: el que diu cada persona que votaria. El CEO publica, en canvi, una **estimació** de vot i d'escons, que corregeix la intenció directa amb un procediment documentat en diversos passos (vegeu la metodologia de cada baròmetre). Les dues xifres són diferents, i no s'han de confondre: presentar la intenció directa com si fos l'estimació del CEO és un error, i pot fer pensar que les dades publicades estan manipulades.

Quan una anàlisi fa servir una variable d'intenció de vot (`INT_PARLAMENT_VOT`, `INT_PARLAMENT_VOT_R`...), el resultat porta un bloc `vote_intention` amb l'avís i l'enllaç a l'informe de resultats de l'estudi, on hi ha l'estimació oficial. Al REO 1169, l'informe és el dossier de premsa (`informe_resultats_1`), i `ceo_read_document` amb `"search": "estimació"` la localitza.

## 9. Com informar dels resultats

Tot resultat analític inclou un bloc `method`. Quan doneu una xifra, n'heu d'indicar com a mínim:

* l'estudi i el número REO;
* la pregunta (redacció o nom de la variable);
* si s'han exclòs els NS/NC;
* la variable de ponderació;
* la base (n);
* els filtres aplicats, si n'hi ha;
* si doneu un interval, el nivell de confiança i el disseny amb què s'ha calculat (camp `design`);
* si les dades venen d'un fitxer acumulat, quin fitxer i quines onades;
* si és intenció de vot, que és intenció directa i no l'estimació del CEO;
* que les xifres s'han calculat a demanda a partir dels microdades, i que no són resultats publicats pel CEO.

**Exemple de redacció:**

> Segons el Baròmetre d'Opinió Política de la 2a onada de 2026 del CEO (REO 1169, treball de camp de l'1 de setembre al 5 d'octubre de 2026), el 46,5 % de les persones amb opinió vol que Catalunya esdevingui un Estat independent (interval de confiança al 95 %: 44,1 – 48,9 %) i el 53,5 % no ho vol (n = 1.870; s'exclouen les respostes "no ho sap" i "no contesta"; dades ponderades amb PONDERA; l'interval té en compte el disseny mostral, amb les seccions censals com a conglomerats i els estrats de la mostra).

**Font recomanada:**

> Centre d'Estudis d'Opinió. *Baròmetre d'Opinió Política. 2a onada 2026* (REO 1169). Microdades anonimitzades. Registre d'Estudis d'Opinió, Generalitat de Catalunya. Consultat a través de ceo-mcp.

Per a dades de fitxers acumulats:

> Centre d'Estudis d'Opinió. *Baròmetre d'Opinió Política: microdades acumulades, enquestes presencials* (onades REO 1145 a 1169). Generalitat de Catalunya. Versió consultada el desembre de 2026, a través de ceo-mcp.

Com que el CEO actualitza els fitxers acumulats, indiqueu quan els vau consultar. Podeu demanar a l'assistent que acompanyi cada xifra d'aquesta informació; ho té indicat a la descripció de les eines, però convé recordar-ho si genereu un informe.

**Nota de font ja redactada.** Cada resultat d'anàlisi porta un camp `source_note` amb una línia per posar sota una taula o un gràfic:

> Font: Centre d'Estudis d'Opinió (CEO), REO 1169 (Baròmetre d'Opinió Política. 2a onada 2026). Càlcul propi a partir de les microdades: ponderat amb PONDERA; n = 2.000; intervals de confiança del 95%. No són xifres oficials del CEO.

En una tendència, la base és l'interval de bases de les onades (per exemple, `n = 1.800–2.000 per onada`). En un canvi de panel, és el nombre de persones de totes dues onades. La nota no diu quina pregunta és ni quins filtres o exclusions s'han aplicat: afegiu-ho al títol o al peu, a partir del bloc `method`.

### Gràfics

L'assistent pot fer gràfics a partir dels resultats de les eines: Claude Desktop i claude.ai els dibuixen directament, i a Claude Code, Positron o RStudio es poden fer amb R. Demaneu-ho amb la mateixa pregunta (*"Fes un gràfic de l'evolució del suport a la independència als BOP presencials des del 2020"*) o després d'una anàlisi (*"Fes-ne un gràfic"*).

Les eines indiquen a l'assistent com fer-los:

* **Les xifres es dibuixen tal com surten de les eines.** No s'han de tornar a calcular des del fitxer `.sav`: es perdrien la ponderació, el disseny mostral i l'exclusió dels codis de valor perdut.
* **Les categories van en l'ordre de l'escala**, el mateix que donen les eines.
* **S'hi mostren els intervals de confiança**, amb barres d'error o bandes.
* **Les estimacions amb base petita es marquen o es treuen** (`low_base`, `suppressed`).
* **Les onades se situen en un eix temporal** per la data d'inici del treball de camp (`fieldwork_start`), o per l'any i el mes. Les onades sense la pregunta (`waves_without_data`) no s'uneixen amb una línia.
* **Sota el gràfic hi va la nota de font** (`source_note`), traduïda si la conversa és en una altra llengua.

Si treballeu en R, feu el gràfic amb el resultat de la funció (vegeu l'[apartat 6.15](#615-fer-servir-les-funcions-des-dr)), no amb el fitxer de microdades.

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
| `The mean of 'X' would include codes that are not answers on its scale: ...` | Queden codis NS/NC, "Valor perdut per..." o fora de l'escala. | Fer servir `drop_dk_na: true` o l'`exclude_codes` que proposa el missatge. |
| `'SECCIO_TEORICA' describes the sample design or identifies respondents ...` | S'ha posat una variable de disseny o d'identificació com a filtre o com a grup. | Treure-la: el disseny es té en compte automàticament. |
| `... is not a panel` | S'ha demanat `ceo_panel_change` sobre un fitxer que no és un panel. | Fer servir `ceo_compare`. |
| `Wave nnnn is not in REO. Waves: ...` | L'onada no existeix al fitxer. | Triar una de les onades que llista el missatge. |
| `Only one group of 'X' remains ...; nothing to compare.` | Després dels filtres només queda un grup. | Revisar `groups` i els filtres. |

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
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | Carpeta on es guarden els fitxers descarregats, el text extret dels PDF i el catàleg de preguntes (`questions/`). `update_questions()` ha de fer servir la mateixa carpeta que el servidor. |
| `CEO_MCP_MAX_DATASETS` | `4` | Nombre de fitxers de microdades que es mantenen a la memòria. |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Mida màxima d'una descàrrega. |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Segons que es guarden les consultes al registre, la còpia local del registre (`register.json`, a la memòria cau) i el catàleg de fitxers acumulats. |
| `CEO_MCP_MERGED_REFRESH` | `86400` | Segons entre comprovacions de si hi ha una versió nova d'un fitxer acumulat (per defecte, un dia). |
| `CEO_MCP_QUESTIONS_URL` | el fitxer de la *release* `questions-catalogue` del repositori | Adreça del catàleg de preguntes publicat. Amb `none`, no es baixa i només es fa servir el catàleg local (`update_questions()`). Sense cap catàleg, `ceo_search_studies` busca només a les descripcions. |
| `CEO_MCP_QUESTIONS_REFRESH` | `86400` | Segons entre comprovacions de si hi ha un catàleg de preguntes nou. |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Temps màxim d'espera de les consultes al registre, en segons. |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Temps màxim d'espera de les descàrregues, en segons. |
| `CEO_MCP_MIN_BASE` | `50` | Base sense ponderar per sota de la qual una estimació es marca com a `low_base`. |
| `CEO_MCP_SUPPRESS_BASE` | `10` | Base sense ponderar per sota de la qual una estimació se suprimeix. |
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
Cal tenir R instal·lat, però no cal saber-ne: l'assistent fa les crides. Si en sabeu, podeu fer servir les mateixes funcions als vostres scripts (vegeu l'[apartat 6.15](#615-fer-servir-les-funcions-des-dr)).

**Les xifres coincideixen amb les que publica el CEO?**
Haurien de coincidir quan es fan les mateixes opcions: mateix pes, NS/NC inclosos i mateixa base. Per defecte, els percentatges mantenen els NS/NC, com les taules del CEO. Si trobeu diferències, compareu el bloc `method` amb la nota metodològica de les taules publicades. Una excepció important: l'estimació de vot del CEO no coincidirà mai amb la intenció directa de vot dels microdades (vegeu l'[apartat 8.7](#87-intenció-directa-de-vot-i-estimació-del-ceo)).

**Els fitxers acumulats donen les mateixes xifres que els de cada estudi?**
Per a les onades comprovades (REO 1145, 1167 i 1169), sí, exactament, també els intervals. Tingueu en compte que el CEO pot revisar els fitxers acumulats quan hi afegeix onades.

**Quina diferència hi ha entre analitzar un fitxer acumulat i un d'un sol estudi?**
Cap, per a una sola onada: filtreu per `REO`. L'avantatge del fitxer acumulat és que permet sèries i agregar onades (per exemple, tot un any) en una sola crida.

**Puc fer regressions o models?**
No des de l'assistent: les eines calculen percentatges, taules creuades, mitjanes, índexs, sèries i comparacions entre grups o onades. Per a models, des d'R podeu carregar l'estudi amb `ceomcp::load_study()`, llegir les columnes que vulgueu i fer-hi servir `survey::svyglm()` o qualsevol altre paquet.

**Les dades surten del meu ordinador?**
El servidor només descarrega dades públiques del portal de dades obertes de la Generalitat i fa els càlculs localment. Els resultats els rep l'assistent d'IA que feu servir, com qualsevol altra part de la conversa.

**L'assistent pot inventar-se xifres?**
Les xifres que surten de les eines són càlculs reals sobre els microdades. El risc és que l'assistent les resumeixi malament o que doni una xifra sense haver cridat cap eina. Per això cada resultat inclou el bloc `method`: demaneu-li que el mostri si dubteu d'un número.

**Com cito l'eina?**
Citeu sempre l'estudi del CEO (vegeu l'[apartat 9](#9-com-informar-dels-resultats)). Si voleu esmentar l'eina: *ceo-mcp*, https://github.com/jordi-munoz/ceo-mcp.

**On puc informar d'errors o fer suggeriments?**
A la pàgina d'*issues* del repositori: https://github.com/jordi-munoz/ceo-mcp/issues.
