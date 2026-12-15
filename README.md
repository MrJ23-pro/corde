# Corde

Une corde à linge sous la barre des menus de macOS. Chaque capture d'écran, et ce que vous copiez, s'y accroche.
Posez le pointeur au milieu de la barre des menus : la corde descend. Éloignez-le : elle remonte.

macOS 14 ou plus récent, Apple Silicon et Intel.

## Gestes

| | |
|:--|:--|
| Clic | Copie l'élément |
| Double-clic | Ouvre (Aperçu, navigateur…). Une note s'ouvre pour être modifiée |
| Clic maintenu | Annoter une image, découper une vidéo, modifier une note |
| Maj-clic | Sélectionne plusieurs éléments. Le menu, ⌘C, ⌫ et le glisser agissent sur tous. Échap ou un clic simple désélectionne |
| Glisser vers une app | Envoie une copie, l'élément reste sur la corde |
| Glisser vers un dossier | L'y range, il quitte la corde |
| Glisser vers la corbeille, ou la croix | Décroche l'élément |
| Clic droit | Partager, épingler, garder devant moi, coup d'œil, enregistrer sur le Bureau… |

Le pointeur sur la corde :

| | |
|:--|:--|
| <kbd>⌘</kbd> <kbd>Z</kbd> | Annule la dernière action : décrocher, épingler, enregistrer sur le Bureau |
| <kbd>⌘</kbd> <kbd>C</kbd> | Copie la sélection, ou l'élément sous le pointeur |
| <kbd>⌫</kbd> | Décroche la sélection, ou l'élément sous le pointeur |
| <kbd>Espace</kbd> | Coup d'œil |
| <kbd>Échap</kbd> | Désélectionne, ou range la corde |

Partout :

| | |
|:--|:--|
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>T</kbd> | Afficher ou ranger la corde |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>F</kbd> | Rechercher (y compris le texte lu dans les captures). <kbd>Entrée</kbd> copie le résultat le plus récent |

Les deux raccourcis se changent dans Réglages › Raccourcis…

## Personnaliser

- **Thème** : Classique, Girly, Kawaii, Pastel, Nuit.
- **Taille** : petite, moyenne, grande.
- **Réglages** : descendre au survol, montrer chaque nouvelle capture, agrandir au survol, ouvrir au démarrage.
- **Langue** : français, anglais, espagnol, allemand, italien, portugais (Brésil), ou comme le système.

## Captures d'écran

Au premier lancement, Corde propose de s'occuper des captures : elles vont dans Images › Corde au lieu du Bureau,
sans la vignette flottante, et s'accrochent aussitôt. Les réglages d'origine sont remis en place quand Corde quitte
ou quand l'option est désactivée dans le menu.

Ce qui est copié (texte, liens, images) s'active dans « Accrocher ce que je copie ». Les mots de passe marqués
comme confidentiels par les gestionnaires de mots de passe ne sont jamais gardés.

Tout reste sur le Mac : pas de compte, pas de réseau.

## Compiler

```sh
scripts/build.sh          # build/Corde.app
scripts/make-dmg.sh       # build/Corde-1.0.0.dmg
```

Vérifications :

```sh
swift run CordeChecks
swift scripts/check-strings.swift .
```
