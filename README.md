# BOX — installation immersive sur le changement climatique

Boîte immersive (4 murs + sol projetés), pilotée par TouchDesigner, avec une caméra Orbbec Femto pour capter la position du public.

## Arborescence

```
box.toe                    projet principal (coquille : il charge les composants)
components/                un .tox externe par composant
  root_generator.tox       réseau de racines simple (1 réseau)
  multi_network.tox        4 réseaux terre / eau / feu / air qui se colonisent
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

### `multi_network` — 4 réseaux qui se colonisent

- **Croissance** (`generator.py`, Script TOP `netmap`) : les 4 réseaux poussent en même temps depuis leurs points de départ, chacun à sa vitesse, avec son propre style (branches, angle, sinuosité). Ils se partagent l'espace ; quand une pointe rencontre un autre réseau, elle s'y connecte (point de contact).
- **Colonisation** (`state_shader.glsl`, boucle Feedback) : simulation pixel par pixel sur GPU. Un réseau de poids plus fort prend progressivement les branches d'un réseau plus faible, à partir des points de contact. Vitesse = *Vitesse de colonisation* × (poids du plus fort − poids du plus faible). Poids égaux : pas de colonisation. Les poids peuvent changer en direct.
- **Rendu** (`render_shader.glsl` + `glow_shader.glsl`) : couleur du propriétaire actuel, transition de couleur et éclat au moment de la colonisation, impulsions, scintillement, glow.
- **Territoires** : CHOP `territories` (canaux `terre`, `eau`, `feu`, `air`) = part de pixels de chaque réseau, aussi visible en page *Info*. Utile pour relier au son ou aux données.

Pages de paramètres : *Global* (régénérer, seed, points de départ définis ou aléatoires, vitesse de colonisation), une page par réseau (*Terre*, *Eau*, *Feu*, *Air* : actif, poids, couleur, luminosité, départ X/Y, vitesse, délai, branches...), *Reseau*, *Lumiere*, *Info*.

### `root_generator` — réseau simple

Un réseau de racines lumineux pousse depuis un point (aléatoire ou Start X/Y, à relier au capteur) et couvre tout l'écran.

## Note licence

La licence Non-Commercial limite la résolution à 1280 px : la résolution par défaut est 1280×720. Les shaders lisent les cartes en UV, donc tout s'adapte si la résolution change.
