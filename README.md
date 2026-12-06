# ceo-mcp

**Català** · [English](README.en.md)

Servidor MCP (Model Context Protocol), escrit en R, per al Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió (CEO, Generalitat de Catalunya). Permet als assistents d'IA cercar estudis al registre, llegir-ne els documents i calcular estimacions basades en el disseny mostral (percentatges, taules creuades, mitjanes i sèries d'onades) a partir dels microdades anonimitzades dels estudis i dels fitxers acumulats del CEO. Funciona amb qualsevol client MCP: Claude Code, Claude Desktop, OpenAI Codex, Gemini CLI, Cursor, VS Code amb GitHub Copilot i altres.

El paquet es diu `ceomcp`. Llegeix els fitxers amb `haven` i estima les variàncies amb `survey`, i fa servir automàticament les variables de disseny mostral quan el fitxer en té. Cada resultat porta la informació de com s'ha obtingut: l'estudi, el pes, els filtres, cada exclusió, les bases i el disseny.

La [guia d'usuari](docs/guia-usuari.md) explica amb detall com fer-lo servir, amb exemples reals.

## Fonts de dades

* Metadades del registre: el conjunt de dades obertes [Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e), consultat a través de l'API SODA de Socrata (`m5mb-xt5e`).
* Documents i microdades: els fitxers enllaçats a cada registre, allotjats a `documents.dadesobertes.gencat.cat`.
* Microdades acumulades: els fitxers de la [pàgina de microdades](https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades) del CEO, al mateix servidor. No són al registre.

No cal cap autenticació. Es pot configurar una clau d'aplicació de Socrata per tenir límits de consulta més alts (vegeu Configuració). Les dades les publica el CEO d'acord amb les condicions d'ús del portal i s'han de citar com correspon.

## Eines

Totes les eines són de només lectura.

| Eina | Funció |
|---|---|
| `ceo_search_studies` | Cerca al registre per text, col·lecció (Baròmetres, Òmnibus...), descriptor temàtic, anys del treball de camp, metodologia, promotor i disponibilitat de microdades. Cerca sobre una còpia local del registre: ignora els accents i les formes de les paraules, i afegeix sinònims en català, castellà i anglès. També busca a les etiquetes de les preguntes dels estudis que publiquen microdades SPSS, i mostra les preguntes coincidents (`matched_questions`). L'assistent hi pot afegir reformulacions de la consulta (`alternative_queries`), que es busquen i es combinen amb la consulta. Quan no troba res, explica per què. |
| `ceo_search_questions` | Cerca noms i etiquetes de variables SPSS en un catàleg local de diversos estudis. Mostra el REO, la variable i el fitxer. Les etiquetes poden diferir del text del qüestionari. |
| `ceo_get_study` | Fitxa completa d'un o més estudis: treball de camp, univers, mostra, error mostral, enllaços a tots els documents i fitxers de microdades, i els fitxers acumulats que també contenen l'estudi. |
| `ceo_read_document` | Text d'un qüestionari, fitxa tècnica, informe (PDF) o taules estadístiques (.xls, .xlsx, .csv), pàgina a pàgina, o fragments al voltant d'una expressió. |
| `ceo_list_merged_datasets` | Els fitxers de microdades acumulades, llegits del catàleg de dades obertes del CEO (`gp4k-sxxn`): onades, dates, mode d'administració, univers i estat. |
| `ceo_list_variables` | Llista o cerca variables pel nom i l'etiqueta, en un o més estudis o fitxers acumulats, o en tots els acumulats descarregats alhora (`["all_merged"]`). Indica també el pes, altres pesos, les variables de disseny i l'identificador del panel. |
| `ceo_describe_variables` | Etiquetes de les variables i dels valors, valors perduts declarats, tipus dels codis "Valor perdut per...", rangs, versió crua o recodificada (`_R`) i avís d'intenció directa de vot. |
| `ceo_frequencies` | Percentatges ponderats amb errors típics, intervals de confiança logit i efectes de disseny. |
| `ceo_crosstab` | Taula creuada ponderada amb percentatges per columna, per fila o sobre el total, error típic i interval de confiança de cada cel·la, i prova de Rao-Scott. |
| `ceo_summarize` | Mitjana ponderada amb error típic, interval de confiança i efecte de disseny, opcionalment per grups (d'una a tres variables combinades) amb una prova de Wald d'igualtat de mitjanes. També calcula índexs per persona (mitjana de diversos ítems). |
| `ceo_compare` | Diferències d'un percentatge o d'una mitjana entre grups o entre onades, amb error típic, interval i valor p. |
| `ceo_panel_change` | Canvi dins de les mateixes persones entre dues onades del panel longitudinal: canvi de la mitjana, o dels percentatges i transicions entre categories. |
| `ceo_trend` | Percentatges amb intervals de confiança a cada onada d'un fitxer acumulat; cada onada s'estima amb el seu propi disseny. |
| `ceo_loaded_datasets` | Fitxers carregats a la memòria. |

La seqüència recomanada és cercar, llegir el qüestionari, llistar i descriure les variables, i analitzar. Els identificadors no vàlids retornen un error que comença per `BLOCKED`, que indica quina eina resol el problema i, en el cas dels noms de variables, suggereix noms semblants.

Les eines d'anàlisi comparteixen aquests paràmetres:

| Paràmetre | Significat |
|---|---|
| `reo` | Un número REO o l'identificador d'un fitxer acumulat, com ara `"bop_presencial"`. |
| `weight` | `"auto"` (per defecte), `"none"` o el nom d'una variable. |
| `filters` | Casos que es mantenen, com a text: `"EDAT_GR=1,2; SEXE=2"`. |
| `drop_dk_na` | Exclou les categories "no ho sap" / "no contesta" (per defecte `false`; `true` per a les mitjanes). |
| `exclude_codes` | Altres codis a excloure, com a text: `"P29=98,99"`. |
| `keep_declared_missing` | Manté els valors declarats perduts al fitxer SPSS. |
| `cluster`, `strata` | `"auto"` (per defecte), `"none"` o el nom d'una variable. Vegeu Notes metodològiques. |
| `conf_level` | Nivell de confiança (per defecte 0,95). |
| `file_index` | Quin fitxer de microdades cal fer servir quan un estudi en té diversos. |

### Catàleg de preguntes

`ceo_search_questions` fa servir un catàleg de les etiquetes de les variables SPSS de tots els estudis individuals que publiquen microdades. Un [*workflow*](.github/workflows/questions-catalogue.yml) el reconstrueix cada setmana i el publica a la [*release* `questions-catalogue`](https://github.com/jordi-munoz/ceo-mcp/releases/tag/questions-catalogue) (uns 1,2 MB). El servidor el baixa a la primera cerca i en comprova la suma SHA-256; no cal fer res.

Per afegir-hi estudis publicats després del darrer catàleg, o per no dependre de GitHub (`CEO_MCP_QUESTIONS_URL=none`), es pot construir un catàleg local amb el mateix directori de memòria cau que fa servir el servidor:

```bash
Rscript -e 'ceomcp::update_questions(c("1170"))'
```

Sense números, `update_questions()` descarrega els fitxers SPSS de tots els estudis (prop d'1 GB). Les entrades locals s'afegeixen al catàleg publicat i hi tenen prioritat.

### Fitxers acumulats

| Identificador | Fitxer |
|---|---|
| `bop_presencial` | Baròmetre d'Opinió Política, onades presencials des del 2014 (34 onades, 61.838 entrevistes, 1.560 variables; uns 250 MB) |
| `bop_telefonica` | Baròmetre d'Opinió Política, onades telefòniques 2006-2013 |
| `context` | Enquestes de context |
| `vdg_telefonica`, `vdg_presencial`, `vdg_autoadministrada` | Valoració del Govern, segons el mètode de recollida |
| `debats` | Debats |
| `longitudinal` | Enquesta longitudinal |

L'identificador substitueix el número REO a totes les eines de microdades. Cada entrevista conserva el número REO de la seva onada a la variable `REO`, de manera que es poden filtrar onades (`"REO=1169"`) o comparar-les amb `ceo_trend`. Els fitxers es llegeixen a mesura que cal: els noms i les etiquetes de les variables surten de la capçalera, i de les dades només es llegeixen les columnes que necessita cada anàlisi (un parell de segons per al fitxer més gran). El CEO actualitza els fitxers acumulats quan hi afegeix onades, i per això el servidor comprova un cop al dia si n'hi ha una versió nova i, si n'hi ha, la descarrega.

## Instal·lació

Requisits: R 4.1 o posterior.

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp")
```

A Windows, R pot demanar que s'instal·li Rtools: no cal, el paquet és R pur.

Per comprovar l'accés al registre i carregar un estudi (per defecte el REO 1169, la 2a onada de 2026 del Baròmetre d'Opinió Política), o per descarregar per avançat un fitxer acumulat:

```bash
Rscript -e "ceomcp::check()"
Rscript -e "ceomcp::check('bop_presencial')"
```

Convé descarregar per avançat el fitxer acumulat més gran: 250 MB poden trigar més que el temps que un client espera una eina.

## Connectar un client

Tots els clients necessiten la mateixa ordre: `Rscript` amb els arguments `-e ceomcp::serve()`. Si el client no troba `Rscript`, indiqueu-ne la ruta completa; a Windows sol ser `C:\Program Files\R\R-x.y.z\bin\Rscript.exe`.

La primera anàlisi d'un estudi en descarrega els microdades, i una sèrie de moltes onades pot trigar uns 15 segons. Augmenteu el temps d'espera de les eines del client quan ho permeti.

### Claude Code

```bash
claude mcp add ceo -- Rscript -e "ceomcp::serve()"
```

### Claude Desktop

Settings, Developer, Edit Config (`claude_desktop_config.json`):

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

### OpenAI Codex (CLI i extensió per a l'editor)

```bash
codex mcp add ceo -- Rscript -e "ceomcp::serve()"
```

o bé, a `~/.codex/config.toml`:

```toml
[mcp_servers.ceo]
command = "Rscript"
args = ["-e", "ceomcp::serve()"]
startup_timeout_sec = 60
tool_timeout_sec = 300
```

### Gemini CLI

`~/.gemini/settings.json` (temps d'espera en mil·lisegons):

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

### Cursor

`~/.cursor/mcp.json` (tots els projectes) o `.cursor/mcp.json` (un sol projecte), amb el mateix bloc `mcpServers` que Claude Desktop.

### VS Code (mode agent de GitHub Copilot)

`.vscode/mcp.json` al projecte, o la configuració d'usuari que s'obre amb *MCP: Open User Configuration*:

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

### HTTP

Per als clients que es connecten a una adreça en lloc de llançar el procés:

```bash
Rscript -e "ceomcp::serve('http', port = 8000)"
```

## Fer servir les funcions des d'R

Les funcions d'estimació es poden cridar directament, sense cap assistent:

```r
library(ceomcp)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_crosstab(ds, "ACTITUD_INDEPENDENCIA", "EDAT_GR")
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")

bop <- load_study("bop_presencial")
svy_trend(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
```

## Configuració

Variables d'entorn, totes opcionals.

| Variable | Per defecte | Significat |
|---|---|---|
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | On es desen els fitxers descarregats i el text extret dels PDF. |
| `CEO_MCP_MAX_DATASETS` | `4` | Nombre de fitxers de microdades que es mantenen a la memòria. |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Mida màxima d'una descàrrega. |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Segons que es guarden a la memòria les consultes al registre. |
| `CEO_MCP_MERGED_REFRESH` | `86400` | Segons entre comprovacions de si hi ha una versió nova d'un fitxer acumulat. |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Temps màxim d'espera de les consultes al registre, en segons. |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Temps màxim d'espera de les descàrregues, en segons. |
| `CEO_MCP_MIN_BASE` | `50` | Base sense ponderar per sota de la qual una estimació es marca com a `low_base`. |
| `CEO_MCP_SUPPRESS_BASE` | `10` | Base sense ponderar per sota de la qual una estimació se suprimeix. |
| `SOCRATA_APP_TOKEN` | cap | Clau d'aplicació de Socrata. |

Els fitxers dels estudis es desen de manera permanent, perquè els documents publicats no canvien; els fitxers acumulats es comproven com s'ha explicat més amunt. Per forçar una actualització, esborreu la carpeta de la memòria cau.

## Notes metodològiques

Cada resultat analític inclou un bloc `method` amb el número REO o el fitxer acumulat, el fitxer utilitzat, el pes, els filtres, cada exclusió amb el nombre de casos, les bases sense ponderar i ponderades, i el disseny. Les xifres que s'obtinguin del servidor haurien d'anar acompanyades d'aquesta informació. També inclou una nota de font ja redactada (`source_note`) per posar sota una taula o un gràfic. Les eines demanen a l'assistent que faci els gràfics amb les xifres i els intervals que retornen, sense tornar-los a calcular a partir de les microdades; les tendències porten les dates del treball de camp de cada onada.

* Ponderació. Amb `weight="auto"` el servidor busca una variable de ponderació pel nom (`PONDERA`, `WEIGHT`...) i després per l'etiqueta. Els noms ambigus (`PES`, `PESO`, `FACTOR`) només compten si l'etiqueta parla de ponderació. El bloc `method` diu com s'ha triat el pes i quines alternatives hi ha. Si no en troba cap, les estimacions són sense ponderar i el bloc `method` ho diu. Un pes detectat pot ser constant: als Baròmetres de 2026, `PONDERA` val 1 per a tothom.
* Valors perduts. Els valors declarats perduts al fitxer SPSS s'exclouen per defecte. Les categories etiquetades com a "no ho sap", "no contesta", "NS/NC" i semblants es mantenen als percentatges i a les taules, com a les taules publicades pel CEO, tret que s'indiqui `drop_dk_na=true`. A les mitjanes s'exclouen per defecte. Es poden excloure altres codis amb `exclude_codes`.
* Codis "Valor perdut per...". Els estudis autoadministrats i el panel fan servir codis com 2222, 7777 o 8888 amb aquesta etiqueta, sense declarar-los perduts al fitxer SPSS. El servidor els reconeix per l'etiqueta (no pel número, perquè els mateixos números són codis vàlids en altres variables): els estructurals (pregunta no feta, filtre, mode, error tècnic, informació no recuperable) s'exclouen sempre, i els de no-resposta (omissió, resposta no classificable, prefereixo no contestar) es tracten com "no contesta". Les mitjanes es neguen a fer-se si queden codis que no són respostes de l'escala, i diuen quins cal excloure.
* Bases petites. Les estimacions sobre menys de 50 casos es marquen com a `low_base`, i les de menys de 10 se suprimeixen. Cada estimació porta també la n efectiva (la base dividida per l'efecte de disseny).
* Intenció de vot. Les variables d'intenció directa de vot porten un avís: no són l'estimació del CEO, que es publica a l'informe de resultats.
* Disseny mostral. Els Baròmetres presencials seleccionen seccions censals dins d'estrats de seccions de comportament polític semblant. Els seus fitxers recullen la secció (`SECCIO_TEORICA`, des del 2019) i l'estrat (`CLUSTER_21` des del 2022, `CLUSTER_24` des de mitjan 2025). Amb els valors per defecte `cluster="auto"` i `strata="auto"`, el servidor fa servir aquestes variables sempre que totes les entrevistes analitzades en tinguin; als fitxers acumulats, els conglomerats i els estrats es defineixen dins de cada onada. Quan no hi són, com a les onades anteriors i a la majoria d'altres estudis, la mostra es tracta com una mostra aleatòria simple ponderada, i els errors típics probablement queden curts: a les onades de 2019 i 2020, que tenen seccions però no estrats, els efectes de disseny són d'aproximadament 2.
* Inferència. Les variàncies s'estimen per linealització de Taylor; els percentatges tenen intervals logit; les taules creuades fan servir la correcció de Rao-Scott de segon ordre; les diferències de mitjanes, una prova de Wald basada en el disseny. Els efectes de disseny es calculen respecte d'una mostra aleatòria simple amb el mateix nombre de casos.
* Comparabilitat. Els fitxers acumulats estan harmonitzats pel CEO: mateixos noms i codis a totes les onades. Per a preguntes sobre més d'una onada, feu-los servir. Entre fitxers d'estudis individuals, els noms, els codis i la redacció canvien; reviseu els qüestionaris. Per comparar onades o grups, feu servir `ceo_compare` en lloc de mirar si els intervals se solapen.
* Panel. El fitxer longitudinal és un panel: `ID_ANONIM` identifica la mateixa persona a diverses onades. Quan una anàlisi agrega onades, la persona és el conglomerat. `ceo_panel_change` compara les mateixes persones entre dues onades; com que el fitxer no té pes de panel, fa servir el pes de l'onada posterior, que no corregeix el desgast del panel.
* Cobertura. Molts estudis antics, i la majoria dels de la col·lecció "Resta d'estudis de la Generalitat", tenen documents però no microdades. Alguns microdades només es publiquen en CSV o Excel; els CSV no tenen etiquetes, i els Excel no es poden llegir.

## Limitacions de la capa MCP

El servidor fa servir [mcptools](https://posit-dev.github.io/mcptools/). Atén les peticions d'una en una, de manera que una descàrrega llarga o una sèrie d'onades endarrereix les altres crides fins que acaba. A més, envia al client un nom de servidor i unes instruccions genèriques; per això el flux de treball recomanat és a la descripció de les eines.

## Desenvolupament

```r
testthat::test_local()
```

Les proves funcionen sense connexió. Fan servir registres reals del REO i un fitxer SPSS i un PDF sintètics, servits a través de funcions de xarxa simulades, i comparen les estimacions ponderades amb càlculs independents.

Organització del codi:

```
R/
  config.R      adreces, catàlegs i configuració
  http.R        accés a la xarxa (consultes al registre, descàrregues, comprovació de versions)
  register.R    cerca i fitxes del registre, memòria cau i descàrregues
  documents.R   extracció i cerca de text dels PDF
  microdata.R   lectura progressiva de fitxers SPSS, Stata i CSV; metadades; detecció del pes
  stats.R       estimacions basades en el disseny amb survey
  tools.R       definició de les eines MCP
  server.R      serve() i check()
docs/
  guia-usuari.md guia d'usuari
```

La versió 0.1 era un servidor en Python amb un complement opcional en R per a l'estadística. Es conserva a l'historial del repositori.

## Llicència

Publicat amb la [Llicència Pública de la Unió Europea v1.2](LICENSE) (EUPL-1.2).
