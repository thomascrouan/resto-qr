# Contexte du projet — resto-qr

> `resto-qr` est le nom du dépôt de code. Le nom commercial du produit n'est pas encore choisi.

> Document de référence du projet. Il résume la vision, le périmètre, l'architecture et les décisions prises.
> Dernière mise à jour : 4 décembre 2026.

## Décisions prises

| Date | Décision |
|---|---|
| 4 déc. 2026 | Dépôt nommé `resto-qr` ; nom commercial à définir. |
| 4 déc. 2026 | Validation des commandes par le serveur : réglage par restaurant (`AUTO` / `STAFF_APPROVAL`, défaut `STAFF_APPROVAL`), voir §2.5. |
| 4 déc. 2026 | Fronts en React + Vite (pas de Next.js). |
| 4 déc. 2026 | Environnement de dev : fichiers édités sur la machine hôte, commandes lancées dans le conteneur `resto-qr` (`docker-compose.yml` et `Dockerfile` à la racine) ; git, gh et Claude Code restent sur l'hôte. Le dev container VS Code est facultatif. |
| 4 déc. 2026 | Deux modes caisse : autonome (MVP) et connecté via HubRise (après le MVP), voir §5.5. |

---

## 1. Vision

Simplifier et fluidifier la prise de commande dans les **restaurants traditionnels avec service à table** grâce à un QR code posé sur chaque table :

- le **client** consulte le menu, commande et paie depuis son téléphone, sans application à installer et sans compte ;
- le **serveur** voit en temps réel l'état de toutes ses tables et sait où il doit intervenir ;
- le **gérant** gère son menu, ses tables, son équipe, et récupère ses ventes.

### Positionnement

Le menu + commande + paiement par QR est devenu un standard (Sunday, Zenchef Pay, Obypay, Innovorder, L'Addition, Lightspeed…). On ne se différencie pas là-dessus mais sur :

1. **La commande en plusieurs temps** : entrée et plat, puis dessert, puis café, dans une même session de table. Les commandes d'une même table sont regroupées avant envoi en cuisine.
2. **Un compagnon du serveur, pas une deuxième caisse** : alertes « table qui attend », « appel serveur », « addition demandée ».
3. **La robustesse en salle** : le service continue malgré une mauvaise connexion (menu en cache, file d'attente des commandes, paiement au serveur en secours).
4. **Un prix simple et public** pour les indépendants.
5. **Titres-restaurant** prévus dans la feuille de route (indispensables le midi).

### Cible du MVP

Restaurants indépendants à service à table. Deux modes de fonctionnement, choisis par restaurant (détail au §5.5) :

- **Mode autonome** : pas de caisse connectée, notre app est la référence (menu, commandes, addition, export des ventes).
- **Mode connecté** : le restaurant garde sa caisse ; nos commandes et paiements y sont envoyés via un concentrateur (HubRise) ou, plus tard, des connexions directes.

Le MVP fonctionne en **mode autonome**, mais l'architecture prévoit dès le départ la couche d'intégration caisse. Le connecteur HubRise est la première étape après le MVP.

---

## 2. Utilisateurs et parcours

### 2.1 Client (convive) — app `client`

1. **Scan du QR code** de la table → ouverture de l'app web (PWA), sans compte.
   - Le QR contient un **jeton signé** (HMAC) identifiant restaurant + table, jamais un simple `?table=12`.
   - Le premier scan ouvre une **session de table** ; les convives suivants rejoignent la même session.
2. **Menu** : catégories, photos, descriptions, prix, options et suppléments (cuisson, accompagnement…), **14 allergènes réglementaires** par plat, produits en rupture grisés en temps réel, multilingue (FR/EN au départ).
3. **Panier partagé de la table**, synchronisé en temps réel entre les téléphones des convives.
4. **Envoi de la commande** :
   - plusieurs commandes possibles pendant la session (« envoyer la suite ») ;
   - confirmation « Commande envoyée ✓ » affichée **uniquement après accusé de réception de l'API** ;
   - selon le réglage du restaurant (voir §2.5), la commande part directement en cuisine ou attend la validation d'un serveur ; le client voit l'état « En attente de validation » puis « Envoyée en cuisine » (ou « Refusée », avec le motif) ;
   - en cas de coupure : commande gardée localement et renvoyée automatiquement (voir §6).
5. **Boutons d'action** : « Appeler un serveur », « Demander l'addition ».
6. **Paiement** :
   - payer le total, payer à parts égales, payer certains articles, montant libre ;
   - pourboire ;
   - carte, Apple Pay, Google Pay (via Stripe) ;
   - secours toujours disponible : « Payer au serveur ».
   - Les titres-restaurant viendront plus tard.
7. Reçu par email (optionnel).

### 2.2 Serveur — app `staff`

- **Plan de salle** avec l'état de chaque table en couleur (voir §4) et un **timer** (« commandé il y a 18 min »).
- **Alertes** : appel serveur, addition demandée, table qui attend depuis trop longtemps.
- **Détail d'une table** : ce qui est commandé, servi, payé, reste à payer.
- **Valider ou refuser les commandes QR** quand le restaurant a activé la validation (voir §2.5), avec un motif en cas de refus (« produit épuisé », « table à vérifier »…).
- **Prendre une commande à la place du client** (client sans téléphone, préférence).
- Marquer des articles comme **servis**, encaisser hors app (« payé au serveur »), clôturer la table.
- Indicateur **« Hors ligne – données de 14h32 »** quand la connexion est perdue.

### 2.3 Gérant — app `staff`, section administration

- Gestion du **menu** : catégories, produits, options, allergènes, photos, prix, disponibilité (rupture en un clic).
- Gestion des **tables** : création, plan de salle, **génération et impression des QR codes**.
- Gestion de l'**équipe** : comptes, rôles, codes PIN, **appareils autorisés**.
- **Récapitulatif journalier des ventes** QR, exportable (CSV), pour l'intégrer à la comptabilité ou à la caisse.

### 2.4 Cuisine (après le MVP)

- Écran cuisine (KDS) listant les commandes à préparer. Pour le MVP : impression ou affichage simple dans l'app `staff`.

### 2.5 Validation des commandes (réglage par restaurant)

Décision : chaque restaurant choisit si les commandes QR partent directement en cuisine ou sont d'abord validées par un serveur.

- Réglage `Restaurant.orderApprovalMode` :
  - `AUTO` : la commande est acceptée dès sa réception et part en cuisine ;
  - `STAFF_APPROVAL` : la commande attend qu'un serveur la valide ou la refuse.
- Valeur par défaut : `STAFF_APPROVAL` (rassurant pour un restaurateur qui découvre l'outil ; il passe en `AUTO` quand il a confiance).
- Le réglage est modifiable par le gérant à tout moment ; il s'applique aux nouvelles commandes, pas à celles déjà en attente.
- Les commandes saisies par un serveur (`source = STAFF`) ne passent jamais par la validation.
- Une commande n'est envoyée en cuisine (impression, écran) et à la caisse (`IntegrationEvent`, mode connecté) **qu'une fois acceptée**.
- Une commande en attente de validation déclenche la surcouche `NEEDS_ATTENTION` sur la table, avec un délai d'alerte paramétrable.

---

## 3. Périmètre

### MVP (inclus)

- Un seul restaurant (le modèle de données est multi-restaurant dès le départ).
- QR par table avec jeton signé, session de table.
- Menu consultable, multilingue FR/EN, allergènes, options, ruptures.
- Panier partagé, commandes multiples par session, idempotence.
- Validation des commandes par le serveur, activable par restaurant (`AUTO` / `STAFF_APPROVAL`).
- App serveur : plan de salle temps réel, statuts colorés, alertes, détail de table, saisie de commande par le serveur.
- Paiement en ligne Stripe : total et parts égales, pourboire, Apple Pay / Google Pay. Secours « payer au serveur ».
- Administration : menu, tables + QR, équipe, appareils.
- Authentification staff : appareil enregistré + code PIN.
- PWA avec menu en cache et file d'attente des commandes hors ligne.
- Export journalier des ventes.
- Couche d'intégration caisse en place (interface `PosConnector`, file d'envoi, correspondances d'identifiants), avec uniquement le connecteur du mode autonome (`NoopConnector`).

### Hors MVP (feuille de route)

- **Mode connecté via HubRise** (première étape après le MVP).
- Paiement par article et montant libre.
- Titres-restaurant (Edenred, Swile, Pluxee, Up…).
- Écran cuisine (KDS).
- Connecteurs directs vers les caisses les plus répandues chez nos clients (L'Addition, Zelty, Lightspeed…).
- Multi-restaurant / multi-sites, Stripe Connect.
- Statistiques (plats populaires, temps moyen par table, CA).
- NFC en plus du QR.
- Emballage natif via Capacitor si besoin (stores, notifications).
- Serveur local sur place (boîtier) pour les établissements mal desservis.

---

## 4. Statuts des tables (cœur de l'app serveur)

Principe : la couleur dit **ce que le serveur doit faire**, pas seulement ce que le client a fait.

| Statut | Couleur | Condition | Action serveur |
|---|---|---|---|
| `FREE` | Gris | Aucune session ouverte | Aucune |
| `SEATED` | Rouge | Session ouverte, aucune commande depuis X min (paramétrable, défaut 5 min) | Aller voir la table |
| `ORDERED` | Orange | Au moins une commande en préparation, non servie | Surveiller |
| `SERVED` | Vert | Tout ce qui est commandé est servi | Aucune |
| `BILL_REQUESTED` | Bleu | Addition demandée ou paiement en cours | Vérifier / encaisser |
| `NEEDS_ATTENTION` | Clignotant (surcouche) | Appel serveur actif, commande à valider (mode `STAFF_APPROVAL`), ou commande en attente depuis trop longtemps | Y aller tout de suite |

- Le statut est **calculé côté API** à partir de la session, des commandes, des paiements et des demandes en cours. Il n'est jamais stocké en dur sans source de vérité.
- `NEEDS_ATTENTION` est une surcouche qui s'ajoute au statut de base.
- Une table passe à `FREE` quand la session est **clôturée** (tout payé, ou clôture manuelle par le staff).

---

## 5. Architecture et stack technique

### 5.1 Vue d'ensemble

```
┌──────────────┐     ┌──────────────┐
│  apps/client │     │  apps/staff  │      PWA React + Vite
│  (convives)  │     │ (serveurs +  │
│              │     │   gérant)    │
└──────┬───────┘     └──────┬───────┘
       │ HTTPS (REST) + WebSocket (Socket.io)
       └──────────┬─────────┘
           ┌──────▼──────┐
           │  apps/api   │  NestJS
           └──┬───────┬──┘
              │       │
      ┌───────▼─┐  ┌──▼─────┐   ┌──────────┐
      │PostgreSQL│ │ Redis  │   │  Stripe  │
      │ (Prisma) │ │ pub/sub│   │ paiement │
      └──────────┘ └────────┘   └──────────┘
```

### 5.2 Monorepo

Gestion : **pnpm workspaces + Turborepo**.

```
resto-qr/
├── .claude/
│   └── CLAUDE.md          → instructions pour Claude Code (importe docs/CONTEXTE_PROJET.md)
├── .devcontainer/
│   └── devcontainer.json  → ouverture du conteneur dans VS Code (facultatif)
├── .github/
│   ├── workflows/         → CI GitHub Actions
│   └── ISSUE_TEMPLATE/    → modèles de tickets (+ pull_request_template.md)
├── apps/
│   ├── client/            → PWA convives (React + Vite)
│   ├── staff/             → PWA serveurs + administration gérant (React + Vite)
│   └── api/               → back (NestJS)
├── packages/
│   └── shared/            → types, schémas Zod, constantes (statuts, allergènes, événements WS)
├── docs/
│   └── CONTEXTE_PROJET.md → document de référence du projet
├── Dockerfile             → image de dev : Node, pnpm, psql
├── docker-compose.yml     → conteneur `resto-qr` + PostgreSQL + Redis (`docker compose up -d`)
├── .env.example           → variables d'environnement à copier en .env (sans secrets)
├── package.json
├── pnpm-workspace.yaml
└── turbo.json
```

### 5.3 Choix techniques

| Domaine | Choix | Raison |
|---|---|---|
| Langage | TypeScript partout, mode `strict` | Types partagés front/back |
| Fronts | React + Vite (applications web côté navigateur, sans rendu serveur), Tailwind CSS | Pas besoin de SEO (accès par QR code et connexion staff), plus simple, hébergement statique |
| Navigation | React Router (ou TanStack Router) | Routage côté navigateur |
| PWA / hors ligne | `vite-plugin-pwa` (service worker Workbox), IndexedDB (via `idb`) | Menu en cache, file d'attente des commandes |
| État serveur côté front | TanStack Query | Cache, re-synchronisation, retry |
| API | NestJS | Structure modulaire, WebSocket intégré, validation |
| Temps réel | Socket.io (+ adaptateur Redis) | Reconnexion automatique, rooms, fallback |
| Base de données | PostgreSQL | Relationnel, transactions |
| ORM | Prisma | Schéma lisible, migrations |
| Validation | Zod (schémas dans `packages/shared`) | Même validation front et back |
| Paiement | Stripe (Payment Element, Apple Pay / Google Pay) ; Stripe Connect plus tard | Fiable, bien documenté |
| Auth staff | Appareil enregistré + code PIN, JWT courte durée + refresh | Connexion en 2 s en plein service |
| Tests | Vitest (unitaires), Supertest (API), Playwright (parcours e2e) | |
| Qualité | ESLint, Prettier | |
| Local | Docker Compose (Postgres + Redis) | |

### 5.4 Ports en local

- `client` : 3000
- `staff` : 3001
- `api` : 4000

### 5.5 Intégration caisse : mode autonome et mode connecté

Chaque restaurant a un réglage `posMode` : `STANDALONE` (autonome) ou `CONNECTED` (connecté à sa caisse).

**Principe** : le cœur métier (sessions, commandes, statuts, paiements) ne connaît jamais une caisse précise. Il passe par une interface commune :

```ts
interface PosConnector {
  pushOrder(order): Promise<PushResult>;        // envoyer une commande à la caisse
  pushPayment(payment): Promise<PushResult>;    // signaler un paiement QR
  closeTable(session): Promise<PushResult>;     // fermer la table côté caisse
  importMenu(): Promise<MenuImport>;            // récupérer le catalogue de la caisse
  fetchOpenBill?(table): Promise<ExternalBill>; // addition ouverte côté caisse, si la caisse le permet
}
```

Implémentations :

- `NoopConnector` — mode autonome (MVP) : ne fait rien, notre app est la référence.
- `HubRiseConnector` — mode connecté via HubRise (après le MVP).
- Connecteurs directs par caisse (plus tard, selon le parc de nos clients).

**File d'envoi (pattern outbox)** :

1. La commande ou le paiement est enregistré dans notre base, dans la même transaction qu'un événement `IntegrationEvent`.
2. Un worker (BullMQ sur Redis) transmet l'événement à la caisse via le connecteur, avec nouvelles tentatives et délai croissant.
3. Si la caisse ou HubRise ne répond pas, le service continue : la commande reste valide chez nous, et l'app serveur affiche un badge « non transmis à la caisse ».

**Correspondances d'identifiants** : champs `externalId` sur `Table`, `Product`, `Option`, `Order`, `Payment` pour relier nos objets à ceux de la caisse.

**Ce qui change selon le mode** :

| | Autonome | Connecté |
|---|---|---|
| Menu | Saisi dans notre admin | Importé depuis la caisse (resynchronisé régulièrement) |
| Commandes QR | Restent chez nous | Envoyées à la caisse |
| Addition de référence | La nôtre | Celle de la caisse |
| Paiement QR | Clôture la table chez nous | Envoyé aussi à la caisse pour fermer la table |
| Export des ventes | Indispensable | Facultatif (la caisse a tout) |

**Point à vérifier avant de développer le mode connecté** : en mode connecté, si le serveur saisit aussi des articles directement dans la caisse, notre app ne les voit pas, sauf si la caisse les renvoie (`fetchOpenBill` ou webhooks). À vérifier avec HubRise : gère-t-il la commande sur place à table, l'ajout à une addition ouverte, la remontée de l'addition et la fermeture de la table ? À défaut, le paiement QR ne couvre que les articles commandés par QR, et le reste est encaissé en caisse.

---

## 6. Robustesse réseau (exigence forte)

Les restaurants ont souvent une mauvaise connexion (sous-sols, salles voûtées, box lente). Une mauvaise connexion doit devenir **un ralentissement, pas une panne**.

### Côté client

- **PWA** : le menu est mis en cache au premier chargement ; navigation et constitution du panier possibles sans réseau.
- **App légère** : images WebP/AVIF compressées, chargement progressif, peu de JavaScript.
- **File d'attente locale** (IndexedDB) des commandes non envoyées, renvoi automatique au retour du réseau, statut visible « En attente de connexion… ».
- **Clé d'idempotence** : chaque commande porte un `clientRequestId` (UUID généré côté client). L'API ne crée jamais deux commandes avec la même clé.
- **QR Wi-Fi** sur la table en complément (à imprimer avec le QR de commande).

### Côté staff

- **Reconnexion automatique** du WebSocket et **resynchronisation de l'état complet** au retour (on ne se fie pas uniquement aux événements reçus).
- **Polling de secours** (10–15 s) si le WebSocket ne tient pas.
- **Indicateur hors ligne** avec l'heure des dernières données.

### Côté conception

- **Identifiants UUID** générés côté appareil quand c'est utile (pas d'auto-incrément pour les entités créées hors ligne), pour permettre plus tard un **serveur local** synchronisé avec le cloud.
- Les fonctions essentielles (commande, statuts) ne doivent pas dépendre de services uniquement disponibles dans le cloud, hors paiement.

### Paiement

Le paiement en ligne nécessite Internet. Secours systématique : « Payer au serveur » (TPE du restaurant), la table passe en `BILL_REQUESTED`.

---

## 7. Sécurité et authentification

- **QR codes** : jeton signé (HMAC avec un secret serveur) contenant `restaurantId` + `tableId` + version. Révocable (changement de version) si un QR est compromis.
- **Session de table** : jeton de session remis au convive après le scan ; requis pour commander et payer.
- **Staff** :
  - comptes par restaurant, rôles `MANAGER`, `WAITER`, (`KITCHEN` plus tard) ;
  - **appareils enregistrés** : le gérant autorise un appareil (scan d'un QR d'enrôlement depuis son compte) ;
  - connexion rapide par **code PIN** (4–6 chiffres) sur un appareil enregistré ;
  - sessions qui expirent en fin de service.
- HTTPS partout, CORS restreint, **limitation de débit** (connexion PIN, création de commandes), validation Zod de toutes les entrées.
- **Journal d'audit** des actions sensibles (annulation de commande, remise, clôture manuelle, changement de prix).
- **RGPD** : aucun compte client, données personnelles minimales (email uniquement si reçu demandé).

---

## 8. Modèle de données (première version)

```
Restaurant
 ├── Table (name, zone, position x/y pour le plan de salle, qrVersion)
 │    └── TableSession (status OPEN/CLOSED, openedAt, closedAt)
 │         ├── Order (clientRequestId UNIQUE, source CLIENT/STAFF, status PENDING_APPROVAL/ACCEPTED/REJECTED, rejectionReason, approvedBy, createdAt)
 │         │    └── OrderItem (productId, quantity, unitPriceCents, notes, status PENDING/SENT/SERVED/CANCELLED)
 │         │         └── OrderItemOption (optionId, priceDeltaCents)
 │         ├── ServiceRequest (type CALL_WAITER/BILL, status OPEN/DONE)
 │         └── Payment (amountCents, tipCents, method ONLINE_CARD/AT_WAITER, status, stripePaymentIntentId)
 ├── Category (name i18n, position)
 │    └── Product (name/description i18n, priceCents, photoUrl, allergens[], available)
 │         └── OptionGroup (name, min, max) → Option (name, priceDeltaCents)
 ├── StaffMember (name, role, pinHash)
 ├── Device (name, enrolledAt, revokedAt)
 ├── PosConnection (provider HUBRISE/…, credentials chiffrés, status) — si posMode = CONNECTED
 ├── IntegrationEvent (type, payload, status PENDING/SENT/FAILED, attempts, lastError)
 └── AuditLog (actor, action, payload, createdAt)
```

`Restaurant.posMode` : `STANDALONE` | `CONNECTED`. `Restaurant.orderApprovalMode` : `AUTO` | `STAFF_APPROVAL` (défaut `STAFF_APPROVAL`). Champ `externalId` (nullable) sur `Table`, `Product`, `Option`, `Order`, `Payment`.

Règles :

- **Prix en centimes (entiers)**, jamais en nombres décimaux.
- **Prix figés dans `OrderItem`** au moment de la commande (le prix du produit peut changer ensuite).
- Dates stockées en **UTC**.
- Allergènes : enum des 14 allergènes réglementaires de l'UE — gluten, crustacés, œufs, poissons, arachides, soja, lait, fruits à coque, céleri, moutarde, graines de sésame, anhydride sulfureux et sulfites, lupin, mollusques.

---

## 9. API et temps réel

### Endpoints principaux (indicatifs)

Client :

- `POST /sessions/scan` — échange le jeton du QR contre une session de table
- `GET /restaurants/:id/menu` — menu complet (mis en cache côté client)
- `GET /sessions/:id` — état de la session (commandes, reste à payer)
- `POST /sessions/:id/orders` — créer une commande (idempotent via `clientRequestId`)
- `POST /sessions/:id/service-requests` — appel serveur / demande d'addition
- `POST /sessions/:id/payments` — créer un paiement (PaymentIntent Stripe)
- `POST /webhooks/stripe` — confirmation des paiements

Staff :

- `POST /staff/auth/pin` — connexion par PIN sur appareil enregistré
- `GET /staff/floor` — état complet de la salle (utilisé aussi pour la resynchronisation)
- `POST /staff/orders/:id/approve` — valider une commande QR (mode `STAFF_APPROVAL`)
- `POST /staff/orders/:id/reject` — refuser une commande QR, avec motif
- `PATCH /staff/order-items/:id` — marquer servi / annuler
- `POST /staff/sessions/:id/orders` — commande saisie par le serveur
- `POST /staff/sessions/:id/close` — clôturer la table
- CRUD admin : menu, tables, QR, équipe, appareils
- `GET /staff/reports/daily?date=` — export des ventes du jour

### Événements WebSocket

Rooms : `restaurant:{id}:staff`, `session:{id}`.

- `table.updated` — nouveau statut calculé d'une table
- `order.created`, `order.updated` (dont passage `PENDING_APPROVAL` → `ACCEPTED` / `REJECTED`, aussi envoyé dans la room `session:{id}` pour informer les convives)
- `cart.updated` — panier partagé d'une session
- `service_request.created`, `service_request.resolved`
- `payment.succeeded`
- `menu.availability_changed` — rupture / retour d'un produit

Les noms d'événements et leurs payloads sont définis dans `packages/shared`.

---

## 10. Règles françaises à respecter

- **Allergènes** : les 14 allergènes doivent être consultables plat par plat dans le menu.
- **Affichage des prix** : le QR code complète la carte affichée, il ne la remplace pas (à rappeler aux restaurateurs).
- **Logiciel de caisse** : un système qui encaisse autre chose que la carte bancaire (espèces, titres-restaurant) relève du régime des logiciels de caisse (certificat ou attestation). Dans le MVP, l'app n'encaisse que par carte via Stripe ; le statut exact est **à faire valider** par un expert-comptable ou un avocat avant de lancer.
- **Accessibilité** : viser WCAG 2.1 AA sur le parcours client (contrastes, tailles, navigation clavier, lecteurs d'écran).

---

## 11. Conventions de code

- Code, noms de variables et commentaires techniques **en anglais** ; interface utilisateur **en français** (puis i18n).
- TypeScript `strict`, pas de `any` sans justification.
- Toute entrée externe validée par un schéma Zod de `packages/shared`.
- Toute création de commande ou de paiement est **idempotente**.
- Le statut d'une table est **calculé côté API**, jamais côté front.
- Petites PR, commits au format Conventional Commits (`feat:`, `fix:`…).
- Chaque fonctionnalité métier a des tests (unitaires pour le calcul des statuts et des montants, e2e pour le parcours commande → paiement).

---

## 12. Plan de développement

1. **Socle** : monorepo, Docker (Postgres + Redis), Prisma + schéma initial, package `shared`, CI lint + tests.
2. **Menu** : API menu + admin menu (staff) + affichage menu (client).
3. **Sessions et commandes** : scan QR → session, panier partagé, commandes idempotentes, validation optionnelle par le serveur (`orderApprovalMode`), événements WebSocket. Les commandes passent déjà par la couche d'intégration (`IntegrationEvent` + `NoopConnector`).
4. **App serveur** : plan de salle, statuts calculés, alertes, détail de table, saisie par le serveur.
5. **Paiement** : Stripe (total, parts égales, pourboire, Apple/Google Pay), webhooks, clôture de table.
6. **Robustesse** : PWA, cache du menu, file d'attente IndexedDB, resynchronisation staff, indicateur hors ligne.
7. **Auth staff** : appareils enregistrés + PIN, rôles, audit.
8. **Export** des ventes et préparation du pilote en restaurant.
9. **Mode connecté** : connecteur HubRise (import du menu, envoi des commandes et paiements, fermeture de table), après vérification de ses capacités pour le service à table.

---

## 13. Questions ouvertes

- Nom commercial du produit (le dépôt s'appelle `resto-qr`).
- Matériel recommandé ou fourni aux restaurants (tablette dédiée, écran fixe) ?
- Prix public et modèle (abonnement seul, ou abonnement + frais de paiement) ?
- Statut réglementaire du paiement QR (caisse certifiée) à valider.
- Restaurants pilotes : lesquels, quelle caisse utilisent-ils, quelle qualité de Wi-Fi ?
- HubRise couvre-t-il le service à table (ajout à une addition ouverte, remontée de l'addition, fermeture de table) pour les caisses de nos pilotes ?
