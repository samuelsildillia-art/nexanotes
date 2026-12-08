# Rapport d'audit de sécurité — NexaNotes


## Synthèse des détections

| Outil | Règle | Fichier et ligne | Gravité | Décision | Justification |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Gitleaks** | `generic-api-key` (`PAPERVAULT_API_KEY`) | `app/config.py:8` | Critique / Bloquante (`exit 1`) | **Corriger** | Clé API codée en dur dans le dépôt et présente dans l'historique Git ; à externaliser via variable d'environnement et révoquer. |
| **Semgrep** | `sqli-string-concat` | `app/<fichier>.py:<ligne>` | `ERROR` | **Corriger** | Requête SQL construite par concaténation / f-string exposant l'application à une injection SQL ; à remplacer par une requête paramétrée (`?`). |
| **Semgrep** | `unsafe-yaml-load` | `app/<fichier>.py:<ligne>` | `ERROR` | **Corriger** | Appel à `yaml.load()` sans `SafeLoader`, permettant l'exécution de code arbitraire lors du parsing YAML ; à remplacer par `yaml.safe_load()`. |
| **Semgrep** | `<regle-python-3>` | `app/<fichier>.py:<ligne>` | `ERROR` | **Corriger** | Vulnérabilité détectée par le ruleset `p/python` (ex. `subprocess` avec `shell=True`, `pickle.loads`, `eval` ou secret/hash faible) ; à corriger. |
| **Semgrep** | `<regle-python-4>` | `app/<fichier>.py:<ligne>` | `ERROR` | **Corriger** | Vulnérabilité détectée par le ruleset `p/python` ; à corriger avant fusion dans `main`. |