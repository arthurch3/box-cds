# BOX — installation immersive sur le changement climatique

Boîte immersive (4 murs + sol projetés), pilotée par TouchDesigner, avec une caméra Orbbec Femto pour capter la position du public.

## Arborescence

```
box.toe                    projet principal (coquille : il charge les composants)
components/                un .tox externe par composant
  root_generator.tox       réseau de racines simple (1 réseau)
  multi_network_v1.tox     4 réseaux terre / eau / feu / air en continu, états repos / action, projetés sur la boîte
  multi_root_2.tox         réseau de racines guidé par des formes (rivière, îlots, arbres)
  multi_network.tox        la boîte : sol + 4 murs, végétation / terre / eau + réseau humain
scripts/<composant>/       scripts Python et shaders GLSL, synchronisés avec les DATs
data/climat/               dataset climat 1950–2025 (valeurs 0–1) + synthèse des variables
docs/apercus/              captures du rendu
```

## Workflow Git (plusieurs ordinateurs)

Chaque composant est un fichier `.tox` **externe** : le COMP pointe vers `components/<nom>.tox` (paramètre *External .tox*, onglet *Common*, chemin relatif), et l'option d'activation de l'external tox est cochée, donc il est rechargé depuis le fichier à l'ouverture du `.toe`. Les scripts et shaders sont des Text DATs avec *File* + *Sync to File* : ils sont lus et écrits directement dans `scripts/`.

**Première installation sur un ordinateur**

```
git clone https://github.com/arthurch3/box-cds.git
```
Puis ouvrir `box-cds/box.toe` dans TouchDesigner. Toujours travailler dans ce dossier cloné : les chemins sont relatifs au `.toe`.

**Modifier un composant**

1. Modifier le COMP dans TouchDesigner.
2. Sauvegarder le composant seul : clic droit sur le COMP → *Save External .tox*. Les scripts/shaders modifiés sont déjà écrits dans `scripts/` grâce à *Sync to File*.
3. Committer uniquement ce qui a changé :
   ```
   git add components/multi_network.tox scripts/multi_network
   git commit -m "multi_network : ..."
   git push
   ```
4. Ne sauvegarder `box.toe` que si la coquille elle-même change (ajout d'un composant, sortie, fenêtres de projection...).

**Récupérer sur l'autre ordinateur**

```
git pull
```
Puis rouvrir `box.toe`, ou, sans fermer TouchDesigner : clic droit sur le COMP concerné → *Reload .tox*. Seul ce composant est mis à jour ; les scripts synchronisés se rechargent depuis `scripts/`.

**À éviter**

- Modifier le même `.tox` sur deux ordinateurs en même temps : Git ne sait pas fusionner deux versions d'un fichier binaire. Faire `git pull` avant de commencer à travailler.
- La *sauvegarde incrémentale* de TouchDesigner crée `box.1.toe`, `box.2.toe`... Ces fichiers sont ignorés par Git ; c'est `box.toe` qui est versionné. Le plus simple est de désactiver *Incremental Save* dans les préférences de TouchDesigner.
- Le composant `mcp_webserver_base` (connexion de Claude à TouchDesigner) pointe vers `touchdesigner-mcp-td/`, qui n'est pas dans le dépôt : sur un ordinateur sans cet outil, TouchDesigner signale simplement un .tox manquant.

## Composants

### `multi_network` — la boîte : sol, 4 murs et réseau humain

**5 sorties** (connecteurs du COMP, dans l'ordre) : `out1_sol` (1496×1496), `out2_nord`, `out3_est`, `out4_sud`, `out5_ouest` (1908×954). Les résolutions se règlent en page *Sorties*. `PREVIEW` montre la boîte dépliée (sol au centre, murs autour, bas des murs contre le sol). Chaque mur est vu depuis l'intérieur de la pièce : nord de gauche (ouest) à droite (est), est de nord à sud, sud d'est à ouest, ouest de sud à nord.

**Espace commun.** Tout est calculé dans un même espace déplié (unité = côté du sol, murs de hauteur 0,5). Les réseaux passent donc naturellement du sol aux murs, et le réseau humain passe aussi d'un mur à l'autre par les arêtes verticales.

**Direction artistique : nature immersive.** Aucune particule, uniquement des matières continues et douces. Une seule palette (page *Palette*) est partagée par les murs et le sol pour qu'ils restent harmonieux : vert forêt profond (fond), forêt, mousse, vert-jaune naturel (lumière) et une brume turquoise légère. Inspirations : les vidéos d'Heleen Blanken, la « Leafy typeface », les installations végétales immersives.

| Réseau | Où | Rendu |
|---|---|---|
| Végétation | murs | texture abstraite de feuillage / herbes hautes : coups de pinceau orientés qui se couchent sous le vent et les rafales, grandes masses d'ombre et de lumière, sous-bois sombre en bas, canopée lumineuse en haut, trouées de brume turquoise. Remplit tout le mur, sans zone noire, et se raccorde sans couture aux angles (page *Murs*) |
| Terre | sol | îlots fermés et resserrés aux bords organiques, séparés par des veines sombres (façon « Leafy »), remplis de vert mousse au cœur sauge, avec des courbes de niveau vert clair qui se referment vers le centre et respirent lentement. Les courbes ne passent jamais sous l'eau (page *Sol*) |
| Eau | sol | un ruisseau calme qui traverse le sol, tracé aléatoire à chaque régénération : fond plus profond au milieu, trois couches de lignes qui se chevauchent (fond, milieu, surface) et glissent lentement, du sarcelle profond à l'aqua pâle, bords teintés de mousse (page *Eau*) |
| Humain | partout | aucun tracé propre : il colonise et remodèle les autres réseaux à partir de chaque personne |

Les réseaux du sol ne montent pas sur les murs.

**Entrée Augmenta** (page *Augmenta*). Le COMP a une entrée DAT (`in_clusters`) : y brancher la table des clusters Augmenta (une ligne d'en-tête, puis une ligne par personne). Les colonnes id / x / y sont trouvées par leur nom (listes réglables, par défaut `id`, `x`/`posx`/`centroid.x`…, `y`/`posy`/`centroid.y`…). *Plage x* / *Plage y* convertissent les coordonnées Augmenta vers le sol (0-1), avec inversion / retournement possibles. Jusqu'à 8 personnes ; *Info > Personnes détectées* les compte. Le trig manuel reste disponible pour tester sans capteur.

**Réseau humain** (page *Humain*) : *Personne détectée (trig)* ajoute une personne manuelle (position aléatoire). Depuis chaque personne, un front se propage sur tout l'espace (`human_shader.glsl`, boucle Feedback). Il n'ajoute pas de calque : là où il passe, la couleur des réseaux existants vire d'abord au rouge, puis leur forme se géométrise : les îlots deviennent des **parcelles** rectangulaires (*Taille des parcelles*) aux courbes de niveau carrées, la rivière prend un tracé « métro » à 45° aux lignes droites, et sur les murs la végétation se redresse et s'aligne en traits raides. *Personne partie* : la nature reprend lentement (*Retour de la nature*). Le CHOP `human_level` et *Info > Part colonisée* donnent l'avancement.

Fichiers : `world.py` (génération), `gen_callbacks.py` (Script TOPs `data` et `persons`, lecture des clusters), `face_shader.glsl` (rendu d'une face), `human_shader.glsl` (propagation humaine), `glow_shader.glsl`, `control.py` (temps, régénération, personne).

### `multi_network_v1` — 4 réseaux en continu, repos / action, sur la boîte

C'est la première version de `multi_network` (commit `a1b94d5`), restaurée dans un composant séparé : 4 réseaux (terre vert, eau bleu, feu rouge, air blanc-gris) partent de points définis, poussent, se connectent quand ils se rencontrent, puis se colonisent selon leur **poids** (0-1) : plus la différence de poids est grande, plus la colonisation est rapide. Chaque réseau a sa page (*Terre*, *Eau*, *Feu*, *Air*) : activation, poids, couleur, départ, vitesse, délai, embranchements. *Info* donne la part de territoire de chacun (CHOP `territories`).

**Projection sur la boîte.** La simulation tourne sur la boîte dépliée en croix (*Reseau > Résolution boîte dépliée*, 1280 par défaut) : sol au centre, murs de hauteur moitié autour, bas de chaque mur contre le sol. Une branche qui sort d'un mur par le côté passe sur le mur voisin, et la colonisation suit le même chemin : les réseaux circulent sur les 5 faces sans couture. Les départs *Startx / Starty* sont des positions sur cette croix (0-1) ; en mode aléatoire ils tombent n'importe où sur le sol ou les murs.

**5 sorties** : `out1_sol` (1496×1496), `out2_nord`, `out3_est`, `out4_sud`, `out5_ouest` (1908×954), réglables en page *Sorties*. Murs vus de l'intérieur, même orientation que `multi_network`. `PREVIEW` montre la croix.

**Génération continue** (page *Continu*). La simulation ne s'arrête jamais : elle avance avec le temps de l'installation et se met à jour toutes les *Updateinterval* secondes (0,2 par défaut). Chaque branche a une durée de vie (*Lifetime* 25 s, ± *Lifevar* 50 %) : les premières branches nées sont les premières à se rétracter (fondu de *Retractdur* s avec une petite lueur *Retractglow*), et de nouvelles pointes repartent du front de croissance pour garder la densité (*Density*, nombre de pointes actives par réseau). Si un réseau disparaît entièrement, il renaît ailleurs.

**Deux modes de rencontre** (*Colonmode*) :

| Mode | Comportement |
|---|---|
| `eat` (manger la couleur) | une seule grille commune : quand deux réseaux se touchent ils se connectent, puis le plus lourd **repeint** l'autre à sa couleur, d'autant plus vite que la différence de poids est grande (*Colonspeed*, *Mindiff*) |
| `overlay` (superposition) | chaque réseau a sa grille et passe au-dessus/en dessous des autres : le **poids** règle la vitesse de propagation (× 0,25 à × 1,75) et le **calque** (poids le plus fort = au-dessus). Le calque du dessous réapparaît quand celui du dessus se rétracte |

**États repos / action** (pages *Etats*, *Humain*). *Stateinfo* affiche l'état courant.

- **Repos** (personne dans la pièce) : tous les réseaux sont teintés de vert (*Idlecolor*, dosage *Idlegreen* : 1 = tout vert, 0 = couleurs propres) et continuent de pousser doucement, les anciennes branches remplacées par les nouvelles.
- **Action** (au moins un visiteur) : chaque visiteur fait naître à sa position un **réseau rouge colonisateur** (*Humancolor*), plus rapide que les autres (*Humanspeed* 100 contre 35-45), sans sinuosité (*Humanwobble* 0) et avec une attraction vers l'extérieur de 0,3 (*Humanoutward*) : des lignes raides qui rayonnent. Il traverse les autres réseaux et leur prend leur couleur en mode `eat` ; en `overlay` il passe au-dessus (poids *Humanweight* + 1). Il repart de la position du visiteur toutes les *Humanreseed* secondes, donc il suit les déplacements. Quand le visiteur part, ses branches se rétractent comme les autres et le vert revient.

**Entrée Augmenta** (page *Augmenta*). Le COMP a une entrée DAT (`in_clusters`) : y brancher la table des clusters Augmenta, une ligne par personne. Les colonnes sont cherchées par nom (*Clusteridcol*, *Clusterxcol*, *Clusterycol* : listes de noms acceptés, par défaut `id`, `x`/`posx`/`centroid.x`..., `y`/...). *Clusterxrange* / *Clusteryrange* donnent l'étendue des coordonnées reçues (0-1 par défaut, à mettre en mètres si besoin), avec *Clusterswapxy*, *Clusterflipx*, *Clusterflipy* pour l'orientation. Les positions sont sur le **sol**. *Personcount* affiche le nombre de visiteurs suivis.

**Test sans capteur** : *Persontrig* simule l'arrivée d'un visiteur (position aléatoire si *Personrandom*, sinon *Personx* / *Persony*), *Personrelease* le fait partir.

Aperçus : `docs/apercus/v1_continu_repos.jpg`, `v1_continu_action.jpg`, `v1_continu_superposition.jpg`.

Fichiers : `generator.py` (simulation continue : croissance sur la croix, durée de vie, deux calques, réseau humain), `control.py` (mises à jour, visiteurs, Augmenta), `script_callbacks.py` (Script TOPs `netmap` / `netmap2` = calques du dessus / du dessous), `state_shader.glsl` (colonisation en mode `eat`), `render_shader.glsl`, `face_crop.glsl` (découpe des faces), `glow_shader.glsl`, `shares_shader.glsl`, `par_exec.py`.

### `multi_root_2` — racines guidées par des formes

Reprend le générateur de `root_generator` (croissance pas à pas, embranchements, évitement des collisions, rendu lumineux avec front de propagation, impulsions et scintillement). La différence : la croissance n'est plus libre. Chaque forme est une **région** (les racines ne peuvent pas en sortir) avec un **champ de direction** que les racines suivent, et ses propres points de départ.

| Forme | Contrainte |
|---|---|
| Rivière | les racines partent de la source (5 départs sur la largeur) et suivent le courant dans le lit : longues lignes parallèles qui se tressent |
| Îlots | les racines partent de la côte et suivent les courbes de niveau de l'îlot : anneaux concentriques fermés ; un îlot ne touche jamais l'eau |
| Arbres | un tronc monte depuis le bas, puis les branches s'ouvrent en éventail dans le houppier |

Page *Formes* : *Forme* (paysage = rivière + îlots, rivière, îlots, forêt, arbre), *Force de la contrainte* (0 = croissance libre comme `root_generator`, 1 = suit strictement la forme), nombre et taille des rivières / îlots / arbres, méandres, *Teinte par forme* et une couleur par forme. Les autres pages (*Generation*, *Reseau*, *Couleurs*, *Lumiere*) sont celles de `root_generator`. Chaque point de départ a son halo (*Lumiere > Rootglow / Rootsize*). Tout se régénère aléatoirement avec *Regenerate*.

Fichiers : `generator.py` (`build_shapes` construit les régions et champs, `grow` fait pousser, `rasterize`), `script_callbacks.py` (Script TOP `netmap`), `roots_callbacks.py` (texture des points de départ), `net_shader.glsl`.

### `root_generator` — réseau simple

Un réseau de racines lumineux pousse depuis un point (aléatoire ou Start X/Y, à relier au capteur) et couvre tout l'écran.

## Note licence

La licence Non-Commercial limite chaque image à 1280 px de côté : les sorties demandées (1908×954 et 1496×1496) sortent pour l'instant en 1280×640 et 1280×1280. Avec une licence Commercial ou Pro, elles sortent à la bonne taille sans rien changer. Les shaders lisent tout en coordonnées relatives, donc rien d'autre ne dépend de la résolution.
