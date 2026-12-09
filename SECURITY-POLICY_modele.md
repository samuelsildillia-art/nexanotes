# Politique de Sécurité — NexaNotes (`SECURITY-POLICY.md`)

Ce document définit les règles de sécurité applicables au dépôt **NexaNotes** et imposées automatiquement par la chaîne d'intégration continue (CI/CD) avant toute fusion vers la branche `main`.

---

## 1. Critères bloquants dans la CI (Quality & Security Gates)

Toute Pull Request ciblant `main` est bloquée (`exit-code: 1` / checks obligatoires) dès lors que l'une des conditions suivantes est détectée :

| Contrôle (Job CI) | Outil & Configuration | Critères bloquants |
| :--- | :--- | :--- |
| **Tests & Build** (`build-test`) | `pytest` + `docker build` | Échec d'au moins un test unitaire/sécurité ou échec de la construction de l'image Docker. |
| **Analyse statique — SAST** (`sast`) | `Semgrep` (`--config p/python --config rules/ --severity ERROR --error`) | Toute alerte de sévérité **`ERROR`** (ex. injection SQL, désérialisation YAML non sécurisée). |
| **Détection de secrets** (`secrets`) | `Gitleaks` (`git /repo --redact -v`) | Tout secret détecté dans le code ou l'historique Git non couvert par une exception validée dans `.gitleaksignore`. |
| **Analyse des dépendances — SCA** (`sca`) | `Trivy` (`scan-type: fs`, `scanners: vuln`, `severity: CRITICAL,HIGH`, `ignore-unfixed: true`) | Toute vulnérabilité de gravité **`CRITICAL`** ou **`HIGH`** disposant d'un correctif disponible (`fixed`) dans les dépendances applicatives (`requirements.txt`). |
| **Scan de l'image Docker** (`image-scan`) | `Trivy` (`scan-type: image`, `scanners: vuln,misconfig,secret`, `severity: CRITICAL,HIGH`, `ignore-unfixed: true`) | Toute vulnérabilité **`CRITICAL`** ou **`HIGH`** corrigée, toute mauvaise configuration (`misconfig`) **`CRITICAL`/`HIGH`** dans le `Dockerfile`, ou tout secret présent dans les couches de l'image. |

---

## 2. Délais de correction par gravité (SLA)

Les délais maximaux de remédiation s'appliquent dès la détection d'une alerte (en CI ou lors d'un scan périodique) :

| Niveau de gravité | Équivalence outils (Trivy / Semgrep / Gitleaks) | Délai maximal de correction | Action immédiate requise |
| :--- | :--- | :--- | :--- |
| **Critique** | `CRITICAL` (Trivy) / Secret actif exposé (Gitleaks) | **24 heures** | Blocage immédiat de la PR ; révocation immédiate de tout secret compromis et correctif prioritaire. |
| **Élevée** | `HIGH` (Trivy) / `ERROR` (Semgrep) | **7 jours** (et bloquant avant fusion sur `main`) | Correction obligatoire avant merge ; mise à jour de dépendance ou refactorisation du code vulnérable. |
| **Moyenne** | `MEDIUM` (Trivy) / `WARNING` (Semgrep) | **30 jours** | Planification dans le sprint courant ou suivant ; suivi dans `RAPPORT.md` ou les issues GitHub. |
| **Faible** | `LOW` (Trivy) / `INFO` (Semgrep) | **90 jours** (ou prochain cycle de maintenance) | Traitement lors des mises à jour régulières de maintenance. |

> **Cas particulier des vulnérabilités sans correctif (`unfixed`) :** Conformément à l'option `ignore-unfixed: true`, les CVE sans version corrective disponible ne bloquent pas le pipeline mais font l'objet d'une veille jusqu'à publication d'un patch.

---

## 3. Format et validation des exceptions

Une exception n'est tolérée que lorsqu'un blocage est un **faux positif** avéré, une **fuite historique dont le secret a déjà été révoqué**, ou un **risque temporairement accepté**.

### Format obligatoire d'une exception

1. **Pour un secret historique révoqué (`.gitleaksignore`) :**
   * Chaque entrée doit contenir un commentaire explicatif précisant la nature du secret et la preuve/mention de révocation, suivi de l'empreinte exacte (`fingerprint`) fournie par Gitleaks :
     ```text
     # <NOM_SECRET> : clé révoquée chez le fournisseur le <AAAA-MM-JJ>, migrée vers variable d'environnement
     <commit_sha>:<chemin_fichier>:<rule_id>:<ligne>
     ```
2. **Pour une règle SAST (`Semgrep`) ou une vulnérabilité (`Trivy`) :**
   * Toute suppression inline (`# nosemgrep: <rule-id>`) ou exception documentée doit mentionner :
     * L'identifiant exact de la règle ou de la CVE (`rule-id` ou `CVE-XXXX-XXXXX`).
     * La justification technique précise (pourquoi le code n'est pas exploitable ou pourquoi la mise à jour est différée).
     * Une **date d'expiration** (90 jours maximum pour une acceptation temporaire).
   * Toute exception doit être consignée dans `RAPPORT.md` (ou dans le descriptif de la Pull Request).

### Processus de validation

* **Interdiction d'auto-validation :** L'auteur de la Pull Request ne peut pas approuver seul sa propre exception.
* **Validation requise :** Toute création ou modification de `.gitleaksignore`, ajout de `# nosemgrep` ou modification de la politique de sécurité nécessite une **revue et approbation explicite d'un pair ou du référent sécurité (AppSec)** avant la fusion dans `main`.

---

## 4. Pratiques strictement interdites

Les pratiques suivantes sont formellement interdites sur l'ensemble du dépôt :

* **Secrets en dur :** Stocker des mots de passe, clés API, jetons d'accès ou certificats privés en clair dans le code source, les fichiers de configuration ou le `Dockerfile` (usage obligatoire des variables d'environnement ou secrets CI).
* **Contournement de la CI :** Désactiver, commenter ou abaisser les seuils de sévérité des jobs `sast`, `secrets`, `sca` ou `image-scan`, ou retirer `exit-code: "1"` sans validation sécurité.
* **Actions GitHub non épinglées par SHA :** Utiliser un tag mutable (ex. `@v4`, `@latest`) au lieu d'un **commit SHA complet sur 40 caractères** pour les actions tierces dans `.github/workflows/`.
* **Modification directe de `main` :** Pousser directement sur `main` (`git push origin main`), fusionner sans Pull Request ou forcer la fusion (`--admin` / bypass) lorsque l'un des contrôles obligatoires (`build-test`, `sast`, `secrets`, `sca`, `image-scan`) est en échec.
* **Réécriture destructive de l'historique partagé :** Effectuer un `git push --force` sur `main` ou supprimer l'historique d'audit sans procédure validée.
* **Patterns de code dangereux :** Utiliser la concaténation de chaînes pour construire des requêtes SQL, appeler `yaml.load()` sans `SafeLoader` (utiliser `yaml.safe_load()`), ou exécuter un conteneur en `root` sans justification.