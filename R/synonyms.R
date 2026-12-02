# Synonym groups for study search, in Catalan, Spanish and English, written
# without accents. A query term that matches any phrase of a group matches
# every phrase of that group. Groups are deliberately topical: they widen a
# search to the ways the register describes a subject, and ranking keeps the
# closest matches first.

SEARCH_SYNONYMS <- list(
  c("independencia", "independence", "independentisme", "sobirania", "soberania", "sovereignty", "autodeterminacio"),
  c("habitatge", "vivienda", "housing", "lloguer", "alquiler"),
  c("bop", "barometre d opinio politica", "barometro de opinion politica", "political opinion barometer"),
  c(
    "canvi climatic", "cambio climatico", "climate change", "climatic", "emergencia climatica",
    "transicio energetica", "transicion energetica", "energy transition", "medi ambient", "medio ambiente",
    "environment", "sostenibilitat", "sostenibilidad", "sustainability"
  ),
  c(
    "conspiracio", "conspiracion", "conspiracy", "conspiranoia", "desinformacio", "desinformacion",
    "disinformation", "fake news", "noticies falses", "noticias falsas"
  ),
  c("immigracio", "inmigracion", "immigration", "immigrants", "inmigrantes", "migracio", "migracion", "migration"),
  c("salut", "salud", "health", "sanitat", "sanidad", "sanitari"),
  c("educacio", "educacion", "education", "escola", "escuela", "ensenyament", "ensenanza"),
  c(
    "treball", "trabajo", "employment", "ocupacio", "empleo", "atur", "paro", "unemployment",
    "insercio laboral", "insercion laboral", "mercat laboral", "mercado laboral", "labour market"
  ),
  c("llengua", "lengua", "language", "us de la llengua", "uso de la lengua", "llengua catalana"),
  c("seguretat", "seguridad", "security", "safety", "delinquencia", "delincuencia", "crime", "victimitzacio"),
  c("joves", "jovenes", "youth", "young people", "joventut", "juventud"),
  c("gent gran", "personas mayores", "elderly", "older people", "vellesa", "vejez", "envelliment", "envejecimiento"),
  c("dones", "mujeres", "women", "genere", "genero", "gender", "igualtat de genere", "igualdad de genero", "feminisme", "feminismo"),
  c("eleccions", "elecciones", "elections", "electoral", "intencio de vot", "intencion de voto", "vote intention"),
  c("transport", "transporte", "mobilitat", "movilidad", "mobility"),
  c("religio", "religion", "religiositat", "religiosidad", "creences religioses"),
  c("unio europea", "union europea", "european union"),
  c("covid", "coronavirus", "pandemia", "pandemic"),
  c("benestar", "bienestar", "wellbeing", "felicitat", "felicidad", "happiness", "qualitat de vida", "calidad de vida"),
  c("intel ligencia artificial", "inteligencia artificial", "artificial intelligence"),
  c("tecnologia", "technology", "digitalitzacio", "digitalizacion", "digitalisation"),
  c("turisme", "turismo", "tourism"),
  c("situacio economica", "situacion economica", "economic situation", "economia", "economy"),
  c("satisfaccio", "satisfaccion", "satisfaction"),
  c("polaritzacio", "polarizacion", "polarisation", "polarization"),
  c("confianca institucional", "confianza institucional", "institutional trust", "confianca en les institucions")
)
