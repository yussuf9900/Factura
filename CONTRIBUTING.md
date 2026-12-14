# Guide de contribution — Stratégie Git (Git Flow)

Ce projet suit la stratégie **Git Flow** combinée aux **Conventional Commits** et à des vérifications automatiques locales (Git hooks) et distantes (GitHub Actions).

## 1. Architecture des branches

### Branches permanentes
- **`main`** : code de production, toujours stable et déployable. Chaque merge sur `main` est tagué avec une version SemVer (`vX.Y.Z`). Aucun commit direct n'est autorisé.
- **`develop`** : branche d'intégration pour la prochaine release. Toutes les fonctionnalités et corrections non urgentes y convergent.

### Branches temporaires
| Préfixe | Source | Cible de merge | Usage |
| :--- | :--- | :--- | :--- |
| `feature/<nom>` | `develop` | `develop` | Nouvelle fonctionnalité |
| `fix/<nom>` | `develop` | `develop` | Correction de bug non urgente |
| `release/vX.Y.Z` | `develop` | `main` **et** `develop` | Préparation d'une release (versioning, changelog, tests finaux) |
| `hotfix/<nom>` | `main` | `main` **et** `develop` | Correction critique en production |
| `docs/<nom>` / `chore/<nom>` | `develop` | `develop` | Documentation, outillage, maintenance |

> **Nommage** : utilisez le `kebab-case` en minuscules (ex. `feature/export-pdf-facture`, `fix/calcul-tva`).

## 2. Convention de commits (Conventional Commits)

Chaque message de commit doit suivre le format :

```text
<type>(<scope optionnel>): <description>
```

Types autorisés :
- `feat` : nouvelle fonctionnalité
- `fix` : correction de bug
- `docs` : documentation uniquement
- `style` : formatage, espaces (sans changement de logique)
- `refactor` : refactoring sans nouvelle fonctionnalité ni correction
- `perf` : amélioration de performance
- `test` : ajout ou correction de tests
- `build` : build, dépendances (`pubspec.yaml`, Gradle, Xcode)
- `ci` : configuration CI/CD (`.github/workflows/`)
- `chore` : maintenance, outillage
- `revert` : annulation d'un commit précédent

Exemples :
- `feat(invoices): ajouter la numérotation automatique`
- `fix(profile): corriger l'enregistrement du logo`
- `chore(git): configurer les hooks locaux`

## 3. Hooks Git locaux

Les hooks sont versionnés dans `.githooks/` :
- **`commit-msg`** : valide le format Conventional Commits.
- **`pre-commit`** : vérifie l'absence de fichiers sensibles/volumineux (> 5 Mo), contrôle `dart format` sur les fichiers stagés et exécute `flutter analyze`.
- **`pre-push`** : exécute `flutter test` avant tout push.

Pour activer les hooks après un clone :
```bash
git config core.hooksPath .githooks
```

## 4. Workflow type

### Développer une fonctionnalité
```bash
git checkout develop
git pull origin develop
git checkout -b feature/ma-fonctionnalite
# ... commits ...
git push -u origin feature/ma-fonctionnalite
# Ouvrir une Pull Request vers develop
```

### Publier une release
```bash
git checkout develop
git checkout -b release/v1.1.0
# Mettre à jour la version dans pubspec.yaml, finaliser les tests
git checkout main
git merge --no-ff release/v1.1.0
git tag -a v1.1.0 -m "chore(release): v1.1.0"
git checkout develop
git merge --no-ff release/v1.1.0
git branch -d release/v1.1.0
git push origin main develop --tags
```

### Appliquer un hotfix
```bash
git checkout main
git checkout -b hotfix/correctif-urgent
# ... commit(s) ...
git checkout main
git merge --no-ff hotfix/correctif-urgent
git tag -a v1.0.1 -m "fix(release): v1.0.1"
git checkout develop
git merge --no-ff hotfix/correctif-urgent
git branch -d hotfix/correctif-urgent
git push origin main develop --tags
```
