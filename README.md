# Fulgurances premières

Application Electron pour explorer les fiches LISÉE (films, musique, livres).

## Démarrage

```bash
npm install
npm start
```

## Icônes

Les icônes utilisent [Material Symbols](https://fonts.google.com/icons) via le package npm `material-symbols` (fonctionne hors ligne).

Usage dans le HTML:

```html
<span class="material-symbols-outlined">home</span>
```

Pour changer la variante (rempli, graisse, taille optique), ajuste `font-variation-settings` dans `src/renderer/styles.css`:

```css
font-variation-settings: 'FILL' 1, 'wght' 600, 'GRAD' 0, 'opsz' 48;
```

Variantes disponibles: `outlined.css`, `rounded.css`, `sharp.css`.

## Structure

```
src/
  main.js              # processus principal Electron
  renderer/
    index.html
    styles.css
```
