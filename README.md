# BOX — installation immersive sur le changement climatique

Boîte immersive (4 murs + sol projetés), pilotée par TouchDesigner, avec une caméra Orbbec Femto pour capter la position du public.

## Arborescence

```
box.toe                    projet principal (coquille : il charge les composants)
components/                un .tox externe par composant
  root_generator.tox       réseau de racines simple (1 réseau)
  multi_network.tox        la boîte : sol + 4 murs, terre / eau / arbres / air + réseau humain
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

Tous les réseaux sont des **nuages de points** : seules les règles de placement changent d'un réseau à l'autre.

| Réseau | Où | Règle des points |
|---|---|---|
| Terre | sol uniquement | points alignés sur des courbes de niveau autour de collines aléatoires (`world.bumps`) ; près de l'eau les courbes épousent les berges et entourent des îlots (*Echanges > Ilots*, *Fréquence des ilots*) |
| Eau | sol uniquement | une grande rivière aléatoire faite de filets de particules : peu de filets, qui s'enroulent en tourbillons et s'entremêlent, deux couches (proche / lointaine) et des zones d'ombre pour la profondeur |
| Arbres | murs | arbres en nuages de points (`world.trees`) placés à des profondeurs différentes : au loin petits, plus hauts sur le mur et plus sombres, tout près grands et légèrement flous (profondeur de champ) ; le pied du tronc sort de la brume |
| Air | murs | spores / pollen qui sortent des feuillages et montent vers le ciel en ondulant (*Hauteur des panaches*, *Vitesse de montée*) |
| Humain | partout | aucun tracé propre : il colonise et remodèle les autres réseaux à partir de chaque personne |

Les réseaux du sol ne montent plus sur les murs. Seule jonction conservée entre murs et sol : au pied des arbres du premier plan, des anneaux topographiques (*Jonction arbres -> anneaux*).

**Échanges** (page *Echanges*) : la sève monte dans les arbres avec la couleur du sol, les berges se teintent de bleu, les spores sont vertes en sortant des feuilles puis blanchissent en montant. Volontairement légers : aucun réseau naturel ne prend le pas sur les autres.

**Entrée Augmenta** (page *Augmenta*). Le COMP a une entrée DAT (`in_clusters`) : y brancher la table des clusters Augmenta (une ligne d'en-tête, puis une ligne par personne). Les colonnes id / x / y sont trouvées par leur nom (listes réglables, par défaut `id`, `x`/`posx`/`centroid.x`…, `y`/`posy`/`centroid.y`…). *Plage x* / *Plage y* convertissent les coordonnées Augmenta vers le sol (0-1), avec inversion / retournement possibles. Jusqu'à 8 personnes ; *Info > Personnes détectées* les compte. Le trig manuel reste disponible pour tester sans capteur.

**Réseau humain** (page *Humain*) : *Personne détectée (trig)* ajoute une personne manuelle (position aléatoire). Depuis chaque personne, un front se propage sur tout l'espace (`human_shader.glsl`, boucle Feedback). Il n'ajoute pas de calque : là où il passe, la couleur des réseaux existants vire d'abord au rouge, puis leur forme se géométrise : courbes de niveau carrées puis **parcelles** rectangulaires (rectangles emboîtés, sillons, jachères ; *Taille des parcelles*), courant redressé sans tourbillons, spores alignées sur une trame, rivière en tracé « métro » à 45°, tourbillons carrés, arbres aux branches droites et points alignés, air en blocs. *Personne partie* : la nature reprend lentement (*Retour de la nature*). Le CHOP `human_level` et *Info > Part colonisée* donnent l'avancement.

Fichiers : `world.py` (génération), `gen_callbacks.py` (Script TOPs `data`, `persons`, `trees_n/e/s/w`, `trees_atlas`, lecture des clusters), `face_shader.glsl` (rendu d'une face), `human_shader.glsl` (propagation humaine), `glow_shader.glsl`, `control.py` (temps, régénération, personne).

### `root_generator` — réseau simple

Un réseau de racines lumineux pousse depuis un point (aléatoire ou Start X/Y, à relier au capteur) et couvre tout l'écran.

## Note licence

La licence Non-Commercial limite chaque image à 1280 px de côté : les sorties demandées (1908×954 et 1496×1496) sortent pour l'instant en 1280×640 et 1280×1280. Avec une licence Commercial ou Pro, elles sortent à la bonne taille sans rien changer. Les shaders lisent tout en coordonnées relatives, donc rien d'autre ne dépend de la résolution.
