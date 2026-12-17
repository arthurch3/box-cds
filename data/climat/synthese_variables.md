# Dataset climat 1950–2025 : synthèse par variable

Fichier : `dataset_climat_1950_2025.csv` (76 lignes, une par année, séparateur virgule, point décimal).

## Structure du CSV

Pour chaque variable, trois colonnes :

- `<variable>` : valeur brute dans son unité
- `<variable>_norm` : valeur normalisée 0–1 (min-max sur 1950–2025, 0 = minimum de la série, 1 = maximum)
- `<variable>_statut` : `obs` (donnée publiée), `interp` (interpolation linéaire entre deux années publiées), `est` (estimation ou extrapolation de ma part, voir ci-dessous), `proj` (projection publiée par la source)

Colonnes en plus :

- `t_norm` : l'année ramenée à 0–1 (1950 = 0, 2025 = 1), pratique pour piloter une timeline
- `foret_perte_norm` : la forêt inversée (0 en 1950, 1 en 2025), pour que toutes les variables « d'impact » montent dans le même sens

Dans TouchDesigner : un File In DAT sur le CSV, puis un DAT to CHOP (ou un Select DAT sur la ligne `t_norm` la plus proche) donne une valeur par variable pour l'année en cours.

## 1. Couverture forestière mondiale (`foret_pct_terres`, `foret_Mha`)

- **Source** : FAO, Global Forest Resources Assessment 2025 (FRA 2025) : 4,14 milliards d'ha en 2025, soit environ 32 % des terres. Pertes nettes de 10,7 Mha/an (1990–2000), 3,68 Mha/an (2000–2015) et 4,12 Mha/an (2015–2025).
- **Unité** : % de la surface terrestre (base 13 003 Mha) et millions d'hectares.
- **Tendance** : de 37,1 % (1950, estimé) à 33,4 % (1990) puis 31,8 % (2025). La déforestation a culminé dans les années 1980 et ralentit depuis 2000, mais ne s'arrête pas.
- **Limites** :
  - Il n'existe pas de série mondiale homogène avant 1990.
  - Les valeurs 1950–1989 sont une **rétro-estimation** avec une perte nette de 12 Mha/an. C'est une valeur entre le chiffre FAO (environ 10 Mha/an nets dans les années 1980) et celui de Williams 2006 (environ 15 Mha/an), d'après [OWID](https://ourworldindata.org/global-deforestation-peak).
  - Entre les années de référence FAO (1990, 2000, 2015, 2025), les valeurs sont interpolées.
  - La courbe est donc lissée : elle ne montre pas de variations d'une année à l'autre.

## 2. Pollution de l'air (`so2_Mt`), dioxyde de soufre

- **Choix** : les émissions de SO₂ sont le seul indicateur de pollution de l'air disponible chaque année depuis 1950 de façon homogène. Les concentrations de PM2.5 ne sont mesurées qu'à partir de 1990 environ. Le SO₂ est le marqueur historique du charbon, des pluies acides et du smog.
- **Source** : CEDS v2024_07_08 (Hoesly et al. 2024), via [Our World in Data](https://ourworldindata.org/grapher/global-so-emissions). La valeur est la somme des 6 continents. Elle exclut le transport maritime et aérien international, qui ne sont pas attribués à un continent : le vrai total mondial est donc un peu plus élevé.
- **Unité** : millions de tonnes de SO₂ par an.
- **Tendance** : de 53 Mt (1950) à un pic de 141 Mt (1979), puis une baisse due aux filtres et aux normes en Europe et aux États-Unis, et après 2006 en Chine. 2020 marque un creux lié au Covid. Le total est d'environ 73 Mt en 2022.
- **Limites** :
  - Les données s'arrêtent en 2022. Pour 2023–2025, c'est une **extrapolation** de la tendance 2015–2019.
  - Attention pour la narration : la courbe **n'est pas exponentielle**. C'est une « bosse », l'histoire d'une pollution que l'on a su réduire. Pour un effet toujours croissant, préférez le CO₂ ou la température comme moteur principal, et utilisez le SO₂ comme couche visuelle (brume, smog) qui s'épaissit puis se dissipe.

## 3. Anomalie de température globale (`temp_anomalie_C`)

- **Source** : NASA GISTEMP v4, moyenne annuelle (via datahub.io/global-temp).
- **Unité** : °C d'écart par rapport à la moyenne 1951–1980. Pour un écart par rapport à l'ère préindustrielle, ajouter environ 0,3 °C.
- **Tendance** : environ 0 °C jusqu'en 1975, puis une forte hausse. Le record est 2024 (+1,28 °C), et 2025 est à +1,19 °C. C'est la courbe la plus « exponentielle » visuellement.
- **Limites** : il y a de la variabilité d'une année à l'autre (El Niño, La Niña). Pour des visuels plus fluides, lissez avec un Filter CHOP ou une moyenne glissante sur 5 ans.

## 4. Niveau marin global (`niveau_mer_mm`)

- **Source** : CSIRO (reconstruction par marégraphes) pour 1950–1992, puis NOAA (altimétrie satellite) pour 1993–2023, via la compilation US EPA (datahub.io/sea-level-rise). Pour 2024 et 2025 : NASA JPL indique +5,9 mm en 2024 et +0,8 mm en 2025, une année de La Niña ([NASA](https://sealevel.jpl.nasa.gov/news/1736/nasa-analysis-shows-la-nina-limited-sea-level-rise-in-2025/)).
- **Unité** : mm, avec 1950 = 0.
- **Tendance** : environ +175 mm depuis 1950. Le rythme s'accélère : environ 1,7 mm/an sur 1950–1980, plus de 4 mm/an aujourd'hui.
- **Limites** :
  - Il y a un raccord entre deux méthodes en 1993, mais l'écart est faible.
  - Les valeurs 2024 et 2025 sont **estimées** à partir des hausses annuelles publiées par la NASA.
  - La série est cumulative, donc toujours croissante, ce qui est idéal pour un niveau d'eau projeté au sol.

## 5. Émissions de gaz à effet de serre (`co2_fossile_Gt`, `ges_total_GtCO2e`)

- **Source** : Global Carbon Project (Global Carbon Budget 2025) via [OWID co2-data](https://github.com/owid/co2-data). Les GES totaux viennent de Jones et al. (CO₂ + CH₄ + N₂O, usage des sols inclus).
- **Unités** :
  - `co2_fossile_Gt` : milliards de tonnes de CO₂ issues des énergies fossiles et de l'industrie.
  - `ges_total_GtCO2e` : milliards de tonnes d'équivalent CO₂ (GWP100).
- **Tendance** : le CO₂ fossile est multiplié par 6,6, de 5,9 Gt (1950) à 39 Gt (2025). Les GES totaux passent de 17 à environ 55 GtCO₂e.
- **Limites** :
  - La valeur CO₂ 2025 est la **projection** du GCP (`proj`).
  - La valeur GES 2025 est **estimée** : la valeur 2024 a été augmentée au même rythme que le CO₂ 2024→2025.
  - L'indicateur principal conseillé est `co2_fossile_Gt` : c'est la donnée la plus solide et la plus connue du public.

## Récap des valeurs non observées

| Variable | Années estimées / interpolées |
|---|---|
| Forêt | 1950–1989 estimées ; 1991–1999, 2001–2014, 2016–2024 interpolées |
| SO₂ | 2023–2025 estimées |
| Niveau marin | 2024–2025 estimées |
| CO₂ fossile | 2025 projection GCP |
| GES total | 2025 estimée |
| Température | aucune |
