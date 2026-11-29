# Isovolt — backend « par chantier » : plan

> ⚠️ **À réviser.** Ce plan a été écrit quand IsoVolt vivait dans le dépôt de monPK et supposait de réutiliser son
> infrastructure (projet Vercel, base Upstash, codes d'accès, panneau, moteur de PK `MonPKCore`). monPK appartient à un
> collègue : IsoVolt et le futur « Mon Hub SE » auront leur propre backend. Le modèle de données (section 4), l'API
> (section 5), le fonctionnement hors ligne (section 6.3) et les lots restent valables ; les sections 1, 3 et la reprise
> du PK GPS sont à refaire.

> Objectif : en saisissant un **code chantier** (ex. `AFNT`) dans l'app Isovolt, un agent rejoint le chantier et retrouve
> **les mesures déjà faites**, **les centres** (points de mesure) **avec leur PK**, **qui a mesuré quoi et quand**, et
> enregistre ses nouvelles mesures dans le même dossier, partagé avec l'équipe.

Statut : plan, rien n'est codé. Les points marqués **[à trancher]** sont regroupés en section 2.

---

## 1. Ce qu'on réutilise déjà (monPK)

| Brique existante | Où | Rôle dans Isovolt |
|---|---|---|
| Fonctions serverless Vercel | `api/*.js`, `vercel.json` | Héberger l'API Isovolt (`api/iso/*`) sans nouveau serveur |
| Codes d'accès (création, coupure, expiration, journal, jetons par téléphone) | `lib/access.js`, `api/access.js`, `api/codes.js` | Modèle direct du **code chantier** : même alphabet sans ambiguïté, même jeton `x-…-token`, même journal |
| Panneau d'administration protégé (`PANEL_PASSWORD`) | `panel.html`, `lib/auth.js` | Nouvel onglet **Chantiers** |
| Sauvegarde nocturne de la base (Vercel Blob privé) | `api/backup.js`, `lib/backup.js` | Étendue aux données Isovolt |
| Calcul du PK par GPS, hors ligne | `swift/MonPKCore` | **PK proposé automatiquement** au moment de la mesure |

---

## 2. Décisions à prendre avant de coder **[à trancher]**

1. **Que recouvre un « centre » ?** Hypothèse retenue ici : un point de mesure nommé (sous-station, poste, armoire, PN…)
   avec une ligne, un PK, éventuellement une voie et des coordonnées GPS. À confirmer, avec 2–3 exemples réels.
2. **Qui crée un chantier et ses centres ?**
   - (a) uniquement depuis le panneau web (toi / un responsable) ;
   - (b) aussi depuis l'app par un « chef de chantier ».
   Recommandé : (a) au départ, (b) plus tard.
3. **Comment identifier l'agent ?**
   - (a) nom saisi librement une fois sur le téléphone ;
   - (b) liste d'agents gérée par chantier + code personnel ;
   - (c) Se connecter avec Apple.
   Recommandé : (b), car fiable pour la traçabilité, sans compte Apple obligatoire.
4. **Le code chantier suffit-il comme protection ?** Un code de 4 lettres type `AFNT` se devine.
   Recommandé : code lisible pour les humains (`AFNT`) **+** un suffixe aléatoire (`AFNT-7K3Q`), ou un code d'équipe distinct par
   agent. Possibilité de couper un code / un téléphone (déjà en place pour monPK).
5. **Saisie hors ligne** : les tunnels et voies isolées n'ont pas de réseau. Recommandé : enregistrement local toujours
   possible, envoi automatique dès que le réseau revient (section 6.3).
6. **Correction / suppression** d'une mesure : modifiable par son auteur pendant 24 h, puis seulement par un
   responsable, avec historique des versions (une mesure de sécurité ne doit pas disparaître sans trace).
7. **Données personnelles (RGPD)** : nom des agents et position GPS sont des données personnelles. Il faut définir une
   durée de conservation (ex. durée du chantier + 1 an), une mention d'information, et qui peut exporter.
8. **Exports attendus** : CSV, PDF « fiche de mesure » par centre, rapport de fin de chantier ? Format imposé par un
   référentiel (MT00494, fiche type) ?

---

## 3. Choix de la base de données

| Option | + | − |
|---|---|---|
| **Upstash Redis** (déjà utilisé) | zéro nouvelle infra, sauvegarde existante | requêtes « toutes les mesures de tel centre / tel agent / entre deux dates » pénibles à écrire et à maintenir |
| **Postgres** (Neon ou Supabase via le Marketplace Vercel) | données relationnelles naturelles (chantier → centres → mesures → agents), filtres et exports simples, contraintes d'intégrité | une dépendance et une variable d'environnement de plus |

**Recommandation : Postgres pour les données Isovolt**, Redis gardé pour ce qu'il fait déjà bien (limitation de débit,
cache des jetons). La sauvegarde nocturne ajoute un export SQL/CSV des tables Isovolt dans Vercel Blob.

---

## 4. Modèle de données

```
chantier      id · code (unique, ex. AFNT-7K3Q) · nom · ligne(s) · date_debut · date_fin · actif · cree_le
centre        id · chantier_id · nom · ligne · pk (ex. "135+663") · voie · lat · lon · note · actif
agent         id · chantier_id · nom · code_perso (haché) · role (agent | chef) · actif
appareil      id · agent_id · jeton (haché) · modele · premiere_vue · derniere_vue · coupe
mesure        id (UUID créé sur le téléphone) · chantier_id · centre_id · agent_id · appareil_id
              · voltmetre (pekly | ca5003 | ca6536) · source (8 | 24) · rv_ohm · calibre
              · u · ut · un · riso_mohm · rho_plus_mohm · rho_moins_mohm · conforme
              · pk_gps · lat · lon · precision_m          ← position au moment de la mesure
              · repere · note · mesure_le (heure téléphone) · recu_le (heure serveur)
              · version · remplace_id (correction) · supprime (booléen, jamais d'effacement réel)
journal       id · chantier_id · qui · quoi (création, correction, coupure de code…) · quand · détail JSON
```

Points clés :
- **L'UUID est créé sur le téléphone** : une mesure envoyée deux fois (réseau instable) n'est jamais dupliquée.
- **Le serveur recalcule R_ISO, ρ+ et ρ−** avec la même logique que `Calcul.swift`, pour éviter toute valeur
  fausse envoyée par une ancienne version de l'app ; un test de parité JS ↔ Swift (comme `outils/parite/` pour monPK)
  garantit que les deux calculs restent identiques.
- **Une correction crée une nouvelle version** (`remplace_id`), l'ancienne reste consultable.

---

## 5. API (`api/iso/*`, JSON, HTTPS)

| Méthode | Route | Rôle | Accès |
|---|---|---|---|
| POST | `/api/iso/rejoindre` | code chantier + agent (+ code perso) → jeton d'appareil | public, limité en débit (Redis) |
| GET | `/api/iso/chantier` | fiche du chantier, centres, agents | jeton |
| GET | `/api/iso/mesures?centre=&agent=&depuis=` | historique filtré, paginé | jeton |
| POST | `/api/iso/mesures` | envoi d'un lot de mesures (idempotent par UUID) | jeton |
| PATCH | `/api/iso/mesures/:id` | correction (nouvelle version) | auteur < 24 h, ou chef |
| GET | `/api/iso/export?format=csv|pdf` | export du chantier | chef / panneau |
| * | `/api/iso/admin/*` | chantiers, centres, agents, codes, coupure d'appareils | panneau (`PANEL_PASSWORD`) |

Sécurité : jetons stockés hachés côté serveur ; limitation de débit sur `rejoindre` (anti-devinette de codes) ; aucune
donnée d'un chantier visible avec le jeton d'un autre chantier ; journal de chaque action sensible.

---

## 6. App iOS

### 6.1 Rejoindre un chantier
- Nouvel écran à la première ouverture (ou depuis la barre d'outils) : **saisir le code chantier**, choisir son nom dans
  la liste des agents, code perso. Le chantier courant s'affiche ensuite sous le titre (ex. « AFNT · Ligne 640 000 »).
- Possibilité de rester **sans chantier** (mode actuel, historique local seulement).

### 6.2 Mesurer sur un centre
- Avant les mesures : **choix du centre** (liste triée par distance GPS, recherche par nom ou PK).
- Le **PK GPS** est proposé automatiquement via `MonPKCore` (même moteur que monPK) ; un écart important avec le PK
  du centre est signalé (« vous êtes à 1,2 km du centre choisi »).
- « Enregistrer » envoie la mesure au chantier (ou la met en file d'attente hors ligne).

### 6.3 Hors ligne
- Chaque mesure est d'abord enregistrée localement (SwiftData, déjà en place pour l'historique).
- Une file d'envoi part dès que le réseau revient (`NWPathMonitor` + `BGTaskScheduler`), avec un indicateur discret :
  « 3 mesures en attente d'envoi ».
- La liste des centres et l'historique du chantier sont mis en cache pour être consultables sans réseau.

### 6.4 Historique du chantier
- L'écran Historique actuel gagne un sélecteur **Mes mesures / Tout le chantier**, des filtres par **centre**, **agent**,
  **date**, **verdict**, et une fiche par centre (évolution de R_ISO dans le temps — Swift Charts).

---

## 7. Panneau web (`panel.html`, onglet « Chantiers »)

- Créer / archiver un chantier, générer son code, le couper.
- Gérer les centres (saisie, ou **import CSV** nom ; ligne ; PK ; voie) et les agents (code perso, coupure).
- Tableau des mesures avec filtres, détail des versions, **export CSV / PDF**.
- Voir les appareils connectés au chantier et les couper (comme pour les codes monPK).

---

## 8. Lots de réalisation

| Lot | Contenu | Résultat vérifiable |
|---|---|---|
| **0 — Décisions** | Réponses à la section 2, exemples réels de centres et de fiche | Modèle de données figé |
| **1 — Socle serveur** | Postgres, tables, `rejoindre`, `chantier`, `mesures` (GET/POST), calcul serveur + test de parité, onglet panneau minimal (créer chantier, centres, agents) | Un chantier `AFNT` créé au panneau, des mesures envoyées par `curl` et relues |
| **2 — App connectée** | Écran « Rejoindre », choix du centre, envoi des mesures, historique du chantier | Deux iPhones sur le même chantier voient les mesures l'un de l'autre |
| **3 — Terrain** | Hors ligne + file d'envoi, PK GPS via `MonPKCore`, alerte d'écart de position | Mesure en mode avion, envoi automatique au retour du réseau |
| **4 — Exploitation** | Corrections versionnées, exports CSV/PDF, import CSV des centres, sauvegarde étendue, conservation RGPD | Export PDF d'un centre conforme au format attendu |

---

## 9. Risques à garder en tête

- **Codes devinables** → suffixe aléatoire + limitation de débit (section 2.4).
- **Divergence de calcul** entre l'app et le serveur → test de parité automatique, déjà éprouvé sur monPK.
- **Heure des téléphones fausse** → conserver `mesure_le` (téléphone) et `recu_le` (serveur).
- **Conflits hors ligne** → mesures en ajout seul (jamais d'écrasement), corrections versionnées.
- **Données personnelles** → conservation limitée, export réservé aux responsables.
