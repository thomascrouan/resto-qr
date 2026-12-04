# CLAUDE.md

Contexte complet du projet (vision, parcours, statuts des tables, modèle de données, API, règles) :
@../docs/CONTEXTE_PROJET.md

## Le projet en bref

resto-qr (nom du dépôt ; nom commercial à définir) : commande et paiement par QR code pour restaurants traditionnels avec service à table.
Trois apps dans un monorepo : `client` (convives), `staff` (serveurs + gérant) et `api` (back).
Deux modes par restaurant : autonome (notre app est la référence) ou connecté à la caisse existante (via HubRise, plus tard).
Exigence forte : le service doit continuer malgré une mauvaise connexion.

## Stack

- Monorepo pnpm workspaces + Turborepo
- `apps/client`, `apps/staff` : React + Vite (pas de Next.js, pas de rendu serveur), React Router, Tailwind CSS, TanStack Query, PWA (`vite-plugin-pwa` + IndexedDB)
- `apps/api` : NestJS, Prisma, PostgreSQL, Socket.io (+ adaptateur Redis), BullMQ (file d'envoi vers la caisse), Stripe
- `packages/shared` : types, schémas Zod, constantes (statuts de table, allergènes, événements WebSocket)
- Tests : Vitest, Supertest, Playwright
- Local : Docker Compose (PostgreSQL + Redis)

## Environnement

Les fichiers sont édités sur la machine hôte ; les commandes (pnpm, prisma…) tournent dans le conteneur Docker `resto-qr` (`docker-compose.yml` + `Dockerfile` à la racine : Node, pnpm, psql), à côté de PostgreSQL et Redis. Le repo est monté dans `/app`.

```bash
docker compose up -d --build   # démarrer app + db + redis
docker exec -it resto-qr bash  # shell dans le conteneur, toutes les commandes pnpm se lancent ici
docker compose stop            # arrêter (données conservées dans le volume pgdata)
```

Git, gh et Claude Code s'utilisent sur la machine hôte. Depuis l'hôte, Postgres est joignable sur `localhost:5433`.
Les serveurs de dev doivent écouter sur `0.0.0.0` pour être accessibles depuis l'hôte.
Dans le conteneur, la base est sur `db:5432` et Redis sur `redis:6379` (variables `DATABASE_URL` et `REDIS_URL` déjà définies).
Toute nouvelle dépendance système passe par le Dockerfile, dans une PR.

## Commandes

```bash
pnpm install
pnpm dev                  # client :3000, staff :3001, api :4000
pnpm build
pnpm lint
pnpm test
pnpm --filter api prisma migrate dev
```

## Règles à toujours respecter

- **Prix en centimes (entiers)**, jamais en décimaux. Prix figés dans `OrderItem` au moment de la commande.
- **Idempotence** : toute création de commande ou de paiement porte un `clientRequestId` (UUID côté client) ; l'API ne crée jamais de doublon.
- **Statut de table calculé côté API** à partir des sessions, commandes, paiements et demandes ; jamais côté front.
- **Validation** : toute entrée externe passe par un schéma Zod de `packages/shared`, partagé front/back.
- **Temps réel** : noms et payloads des événements WebSocket définis dans `packages/shared`. Côté staff, toujours resynchroniser l'état complet (`GET /staff/floor`) après une reconnexion.
- **Hors ligne** : ne jamais afficher « Commande envoyée » avant l'accusé de réception de l'API.
- **QR codes** : jeton signé (HMAC), jamais d'identifiant de table en clair.
- **Validation des commandes** : selon `Restaurant.orderApprovalMode` (`AUTO` / `STAFF_APPROVAL`), une commande QR part directement en cuisine ou attend un serveur. Rien n'est envoyé en cuisine ni à la caisse avant le statut `ACCEPTED`. Les commandes saisies par le staff sont acceptées d'office.
- **Allergènes** : les 14 allergènes UE sont une enum partagée ; chaque produit les expose.
- **Caisse** : le cœur métier ne connaît jamais une caisse précise. Tout échange avec une caisse passe par l'interface `PosConnector` et la file `IntegrationEvent` (pattern outbox). Une caisse injoignable ne doit jamais bloquer une commande ou un paiement.
- Dates en UTC. Identifiants UUID.
- Code et commentaires techniques en anglais, interface en français.
- TypeScript `strict`, pas de `any` non justifié.

## Façon de travailler

- Avancer par petites étapes, en suivant le plan de développement du contexte (§12).
- Avant une fonctionnalité non triviale : proposer un plan, puis l'implémenter.
- Ajouter ou mettre à jour les tests avec chaque fonctionnalité métier.
- Commits au format Conventional Commits (`feat:`, `fix:`, `chore:`…).
- Si une décision n'est pas couverte par le contexte, poser la question plutôt que de deviner, et noter la décision dans `@../docs/CONTEXTE_PROJET.md`.
- Branches : toujours partir de `develop` à jour. Nommage `feat/<n°>-<sujet>`, `fix/…`, `chore/…`, `docs/…`.
- Les PR de ticket visent `develop` (fusion en squash). Seule `develop` est fusionnée dans `main`, pour une version (merge commit + tag).
- Ne jamais pousser directement sur `develop` ni sur `main`.
- Un hook Git (`.githooks/pre-push`) bloque ces push. Ne jamais le contourner avec `--no-verify`.
- Une vérification CI (`source-branch`) met en échec toute PR vers `main` qui ne vient pas de `develop`.
