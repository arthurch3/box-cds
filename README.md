# BOX — installation immersive sur le changement climatique

Boîte immersive (4 murs + sol projetés), pilotée par TouchDesigner, avec une caméra Orbbec Femto pour capter la position du public.

## Contenu

| Chemin | Rôle |
|---|---|
| `touchdesigner/box-isabel.toe` | Projet TouchDesigner principal |
| `touchdesigner/root_generator.tox` | Composant « générateur de racines », réutilisable seul |
| `touchdesigner/root_generator/` | Scripts et shaders du composant en texte (pour lire les diffs) |
| `data/climat/` | Dataset climat 1950–2025 (valeurs normalisées 0–1) et synthèse des variables |
| `docs/apercus/` | Captures du rendu |

## Générateur de racines (`/project1/root_generator`)

Un réseau de racines lumineux pousse depuis un point de départ et couvre tout l'écran.

- `generator.py` : croissance du réseau (marche aléatoire avec branches et évitement des collisions), puis rasterisation dans une texture float : R = distance depuis la racine, G = couverture, B = valeur aléatoire par branche, A = épaisseur.
- `script_callbacks.py` : Script TOP `netmap`. Il régénère la carte quand un paramètre de génération change.
- `net_shader.glsl` : propagation progressive, dégradé de couleur, variations d'intensité, impulsions, front lumineux, halo de racine.
- `glow_shader.glsl` : combine l'image nette, un glow serré et un halo large.
- `control.py` : avance du front à chaque frame, régénération et auto-régénération.

Pages de paramètres du COMP : **Generation** (Régénérer, Seed, point de départ aléatoire ou manuel/capteur via Start X/Y, vitesse, auto-régénération), **Reseau** (branches, sinuosité, espacement, épaisseurs, couverture, résolution), **Couleurs**, **Lumiere** (variation, scintillement, impulsions, respiration, glow, halo) et **Info** (progression en lecture seule).

Note : la licence Non-Commercial limite la résolution à 1280 px ; la résolution par défaut est donc 1280×720. Le shader lit la carte en UV, donc il s'adapte à toute résolution de sortie.

Les fichiers texte de `touchdesigner/root_generator/` sont une copie du contenu des Text DATs. La référence reste le `.toe` / `.tox`.
