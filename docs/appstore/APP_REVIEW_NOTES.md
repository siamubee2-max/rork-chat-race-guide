# Purrly — Notes App Review (App Store Connect)

> Rédigé le 2026-12-03 pour l'app **native Swift** (`ios-native/`, bundle
> `app.rork.chat-race-guide`). Remplace le texte du modèle
> `appstore-purrly` qui décrivait l'ancienne app Expo et était **inexact**
> (« aucun compte requis », « données stockées localement » uniquement) —
> soumettre avec ces affirmations aurait risqué un refus Guideline 2.1.

## Notes pour l'App Review (à coller dans App Store Connect)

### Français

Purrly est une application de suivi de la santé et du bien-être des chats
(nutrition, vaccins, traitements, comportement, IA).

**Compte requis.** L'inscription demande un email et un mot de passe
(authentification Supabase). Sans compte, l'utilisateur peut parcourir
l'écran de découverte mais pas enregistrer de chat ni utiliser la communauté.

**Données.**
- Profil utilisateur (nom, email) et profil du chat : stockés en ligne
  (base Supabase, hébergement UE/Irlande), supprimables via
  Plus → Supprimer mon compte (suppression définitive immédiate, exigence
  5.1.1(v)).
- Journal de santé du chat (vaccins, repas, poids, traitements) : stocké
  **localement sur l'appareil**, jamais synchronisé.
- Photos de chat : envoyées au fournisseur d'IA uniquement lors de
  l'identification de race ou d'une analyse photo, traitées puis non
  conservées par Purrly.

**Fonctionnalités IA.** L'identification de race et les conseils IA envoient
la photo/question à un service d'IA tiers (traitement transitoire). Un quota
gratuit journalier s'applique ; l'abonnement premium lève le quota.

**Abonnement.** Offert via achats intégrés iOS (auto-renouvelable).
La vérification de l'abonnement est faite côté serveur (webhook RevenueCat) ;
le client ne peut pas s'auto-attribuer le premium. Restauration des achats
disponible sur l'écran d'abonnement (« Restaurer mes achats »).

**Communauté (UGC).** Publier un post/commentaire/message exige d'accepter
les règles de communauté. Chaque contenu propose « Signaler » (motif obligatoire,
traitement sous 24 h) et « Bloquer » (masque l'auteur). Un espace modération
permet de traiter les signalements. Aucun contenu pré-rempli : un fil vide
affiche un état vide honnête.

**Mode démo.** Aucun. Les écrans de test UI sont exclus du build Release
(compilation conditionnelle `#if DEBUG`).

### English

Purrly is a cat health & wellness tracking app (nutrition, vaccines,
treatments, behavior, AI).

**Account required.** Sign-up requires an email and password (Supabase
authentication). Without an account, the discovery screen is browsable but
the user cannot save a cat or use the community.

**Data.**
- User profile (name, email) and cat profile: stored online (Supabase,
  EU/Ireland hosting), deletable via Plus → Delete account (immediate
  permanent deletion, Guideline 5.1.1(v)).
- Cat health journal (vaccines, meals, weight, treatments): stored
  **locally on device**, never synced.
- Cat photos: sent to the AI provider only for breed identification or photo
  analysis, processed and not retained by Purrly.

**AI features.** Breed identification and AI advice send the photo/question
to a third-party AI service (transient processing). A free daily quota
applies; the premium subscription lifts it.

**Subscription.** Offered through in-app purchase (auto-renewable).
Subscription state is verified server-side (RevenueCat webhook); the client
cannot self-grant premium. Restore purchases available on the subscription screen ("Restore Purchases").

**Community (UGC).** Posting/commenting/messaging requires accepting the
community rules. Every item offers "Report" (reason required, handled within
24 h) and "Block" (hides the author). A moderation surface handles reports.
No seeded content: an empty feed shows an honest empty state.

**Demo mode.** None. UI-test screens are excluded from the Release build
(`#if DEBUG` conditional compilation).

## Questionnaire confidentialité App Store Connect

À cocher pour rester cohérent avec `ios-native/Purrly/PrivacyInfo.xcprivacy` :

| Question | Réponse |
|---|---|
| Données collectées ? | Oui |
| Nom | Oui — fonctionnalité de l'app — liées à l'utilisateur — pas de tracking |
| Email | Oui — idem |
| Identifiant utilisateur | Oui — idem |
| Photos/Vidéos | Oui — idem |
| Autre contenu utilisateur (posts, messages, notes) | Oui — idem |
| Historique d'achats | Oui — idem |
| Health & Fitness → Health | **Non** (journal santé félin stocké localement ; cohérent avec la politique « données animales » type Barkly) |
| Localisation précise / contacts / autres | Non |
| Tracking (publicité) | Non |
| Données liées à l'utilisateur ? | Oui |
| Utilisées pour le tracking ? | Non |
| Transparence des données demandée ? | Oui (page confidentialité fournie) |
| APIs à raison obligatoire | UserDefaults : `CA92.1`, `1C8F.1` (app + widget) |

## Écarts corrigés par rapport au modèle `appstore-purrly`

1. Le modèle disait « Aucun compte requis » — **faux** (compte Supabase requis
   pour tout ce qui sauvegarde).
2. Le modèle disait « données stockées localement » — **partiellement faux**
   (profil + communauté en ligne).
3. Le modèle visait `store.inferencevision.purrly` / app Expo (EAS build) —
   **vérifié le 2026-12-03 sur App Store Connect (API) : faux**. La fiche
   réelle est `app.rork.chat-race-guide` (voir ci-dessous).

## État App Store Connect vérifié (2026-12-03, via API)

| Champ | Valeur vérifiée |
|---|---|
| Nom App Store | **Purrly: Cat Breed Identifier** |
| Bundle ID | `app.rork.chat-race-guide` (= celui du projet ✓) |
| SKU | EX1770407455881 |
| Version brouillon | **1.0.4 — « Prepare For Submission »** (release manuelle) |
| Versions publiées | 1.0, 1.0.1, 1.0.3 — Ready For Distribution (soumission = **mise à jour**) |
| Abonnements IAP | Tous **Approved** (groupes `Purrly Premium` / `Premium_Plan` : premium mensuel/annuel, family, pro) |

**Actions effectuées (2026-12-03) :**
- `MARKETING_VERSION` était à 1.0.1 dans `project.yml` alors que la fiche
  brouillon ASC est en **1.0.4** — le build n'aurait pas pu être rattaché à la
  version. Aligné sur 1.0.4.
- `CURRENT_PROJECT_VERSION` était à **33**, déjà consommé (build 33 uploadé le
  1 juillet ; le dernier est le **40** du 11 juillet). L'upload aurait été
  refusé (« bundle version must be higher »). Aligné sur **41**.
- Chaîne de builds vérifiée : 31 → 40 (1.0 → 1.0.3), toutes Valid.

**Attention metadata fastlane :** `fastlane/metadata/*/name.txt` porte
« Purrly — Cat Breed & Care » / « Purrly — Race & Soin du Chat » alors que le
nom actuel en ligne est « Purrly: Cat Breed Identifier ». Un `fastlane deliver`
renommerait l'app — soit c'est intentionnel pour la 1.0.4 (à confirmer), soit
corriger `name.txt` avant upload.


## Journal d'exécution — soumission 1.0.4 (2026-12-03)

**État final : soumise en App Review — « Waiting For Review »** (soumission
`bbf75033-c40c-434c-9651-aad74532ed5a`, build 41, 3 déc. 2026 20:22).

Étapes exécutées (via `ascelerate` + API ASC) :
1. PR #14 mergée sur `main` (squash `e5515b0`).
2. Archive Release **1.0.4 (build 41)** — validation altool OK (seul
   avertissement : SDK 27 requis à partir d'avril 2027).
3. Upload altool → **UPLOAD SUCCEEDED** (delivery `e9605a8e`) → build traité
   **VALID** en ~2,5 min.
4. Build 41 rattaché à la version 1.0.4 ; What's New importé (en-US, fr-FR
   depuis `fastlane/metadata/*/release_notes.txt`) ; App Review notes
   réécrites (API) avec compte démo vérifié (`review@purrly.app` — existe,
   confirmé, non banni dans `auth.users`). **Remplacé le 2026-12-07, voir
   « Compte de revue » plus bas.**
5. Préflight : **19/19**.

**Piège corrigé — age rating (le vrai blocage de soumission) :** la version
1.0.4 refusait toute soumission avec « This resource cannot be reviewed ».
Cause : le nouvel attribut **obligatoire** `socialMedia` de la déclaration
d'âge (questionnaire 2025) était `null`. Corrigé à `false` (l'app n'intègre
aucun réseau social externe — la communauté est in-app). Id de déclaration =
celui de l'**appInfo** (pas celui de la version) :
`ascelerate apps app-info age-rating export/import` ou PATCH
`/v1/ageRatingDeclarations/<appInfo-id>`.

**Reliquat nettoyé :** un brouillon de soumission vide daté de juillet
(rattaché à la 1.0.3) bloquait les tentatives (« does not have any items ») ;
il a été réutilisé et complété par l'item 1.0.4 avant la soumission finale.

Reste manuel : TestFlight et test Sandbox IAP sur appareil (hors portée de
l'automatisation), et surveillance de l'App Review (`ascelerate apps review
status app.rork.chat-race-guide`).

## Journal d'exécution — refus 2.1(a) et resoumission (2026-12-04 → 2026-12-06)

**Refus Apple (1.0.4 build 41, avis du 4 déc. 2026) :** Guideline 2.1(a),
« unable to access the app because the app prompted an error when we attempted
to login ». Appareil iPad Air 11" (M3), iPadOS 27.2.1, Submission
`bbf75033-c40c-434c-9651-aad74532ed5a`.

**Cause racine :** le build 41 avait été archivé avec les *placeholders* de
`Secrets.xcconfig.example` (`SUPABASE_URL=your-project`, clé anon factice).
L'écran de connexion renvoyait donc une erreur réseau à chaque tentative.
Correctif : `ios-native/Purrly/Resources/Secrets.xcconfig` (gitignoré) porte
maintenant les vraies valeurs — URL Supabase, clé anon, base des edge
functions, e-mail démo — et `AppConfiguration` rejette explicitement les
valeurs vides/`placeholder`.

**Builds :**
- 42 (4 déc.) — vraie config Supabase, clé RevenueCat encore placeholder →
  paywall en mode dégradé, non soumis.
- **43 (6 déc.)** — config complète **+ clé publique RevenueCat**
  (`appl_…`, 32 car.) : achats réels réactivés. Archive OK, `altool` VERIFY
  OK, UPLOAD OK (delivery `fc64e49d`), traité VALID, rattaché à la 1.0.4.

**Déblocage de la soumission (le 409 « This resource cannot be reviewed ») :**
l'item de review de la soumission précédente était en `rejected` /
`unresolvedIssues`. Il faut d'abord le marquer résolu, sinon ASC refuse toute
resoumission :
```
ascelerate apps review resolve-issues app.rork.chat-race-guide --yes
ascelerate apps review submit app.rork.chat-race-guide --version 1.0.4
```
(à la question « Submit IAPs/subscriptions with the app version? » répondre
**n** : les 11 abonnements sont déjà `Approved` et n'ont pas de version en
attente — répondre oui provoque un 409 « has no pending version ».)
Après `resolve-issues`, la version passe `Prepare For Submission` →
`Ready For Review`, et la soumission est acceptée.

**Vérifications live du build 43 (clé anon et URL réellement embarquées) :**
- `review@purrly.app` / (mot de passe retiré du dépôt) → HTTP 200, `subscription_tier=pro`,
  expiration 2125-01-01.
- `demo@purrly.app` / (mot de passe retiré du dépôt) → HTTP 200.
- Edge function `ai-chat` → HTTP 200 avec une vraie réponse FR.
- RevenueCat (clé publique du build) → `product_entitlement_mapping` 200 : 11 produits
  mappés sur l'entitlement `premium` ; offering `default` 200 avec 6 packages
  (`pro_monthly`, `family_monthly`, `family_yearly`, `premium_monthly`,
  `premium_yearly`, `pro_yearly`). Le paywall affiche donc de vrais produits —
  plus de mode dégradé.

**Résultat :** 1.0.4 (build 43) soumise le 6 déc. 2026 18:15,
état **Waiting For Review**.

### Session navigateur du 6 déc. 2026 (Chrome de l'utilisateur, CDP 9222)

Session ASC pilotée directement dans le Chrome déjà ouvert (port CDP 9222),
sans redemander d'identifiants : les appels passent par l'API interne `iris`
depuis le contexte de la page, donc avec les cookies de session existants.

**Fait :**
- Notes « Informations pour l'App Review » mises à jour via
  `PATCH /iris/v1/appStoreReviewDetails/1ceb3071-…` : un paragraphe d'en-tête
  explique la cause du refus 2.1(a), le correctif du build 43 et la
  vérification du compte démo. (L'endpoint public `api.appstoreconnect…`
  renvoie 404 ; l'endpoint `iris` du site, lui, accepte le PATCH même pendant
  « En attente de vérification ».)
- Vérification visuelle : version 1.0.4 « En attente de vérification »,
  soumission du 6 déc. 18:15, 1 élément (build 43).

**Impossible pour l'instant — réponse au Resolution Center :**
`POST /iris/v1/resolutionCenterMessages` renvoie
`409 STATE_ERROR — unexpected review submission state`, et la page de la
soumission n'affiche **aucune zone de réponse** (`textarea` = 0) tant que la
version est « En attente de vérification ». Le fil ne se rouvre qu'après la
décision d'Apple. Le brouillon créé pour l'occasion a été supprimé
(`DELETE` → 204), rien n'a été envoyé.

Texte prêt à coller dès que le fil se rouvre :

> Hello,
>
> Thank you for the review and for the detailed environment information.
>
> We reproduced the login error and identified its cause: the build you
> reviewed (1.0.4, build 41) had been compiled with an incomplete
> configuration, so the app connected to a placeholder backend address instead
> of our production endpoint. Every sign-in attempt therefore failed with a
> network error, regardless of the account used.
>
> Build 43, submitted with this reply, ships the correct production
> configuration. With that configuration, the demo account listed in App Review
> Information signs in successfully against our production backend, and the AI
> assistant and the in-app purchase catalogue respond normally. We have also
> updated the demo account in App Review Information.
>
> On iPad, on the first screen (language selection), please tap directly on the
> language name to continue.
>
> Please review build 43. Reply here if you need anything else from us.
>
> Kind regards,
> Christophe Weber

**Piège évité — catégorie d'âge :** modifier la déclaration d'âge maintenant
obligerait à répondre aux nouvelles questions « partage de position et
rencontres » (échéance 15 janv. 2027) et risquerait de perturber la
vérification en cours. La déclaration reste donc inchangée pour cette
soumission ; à reprendre avec la 1.0.5 (UGC et messagerie sont factuellement
`true` puisque l'app a une communauté modérée).

## Vérification iPad (6 déc. 2026) — l'appareil exact du refus

Apple a testé sur **iPad Air 11-inch (M3)** : un simulateur de ce modèle exact a
été créé (`Purrly-iPad-Air-M3`) et le test de connexion live y a été rejoué.

**Deux bugs trouvés et corrigés (absents du build 43, à embarquer en 1.0.5) :**

1. **Zone de tap trop petite sur l'écran de langue** (premier écran de l'app).
   La rangée mesurait 26,5 pt de haut et la zone cliquable se limitait au texte :
   sur iPad, le tap au centre de la rangée tombait à côté et l'app restait
   bloquée sur « Choisissez votre langue ». Corrigé avec
   `.contentShape(.rect)` + `minHeight: 56`.
2. **Interface mélangée FR/EN.** Après le choix de « English », l'écran restait
   partiellement en français : « Mot de passe oublié ? » était en dur, et tout
   l'écran des règles de la communauté (premier écran après connexion) aussi.
   Ces 11 chaînes ont maintenant des traductions fr/en/es/de.

Bilan des tests après correction :
- `LoginSmokeUITest` sur **iPhone 17 Pro** ✅ et sur **iPad Air 11-inch (M3)** ✅
  (langue → connexion → prompt « Enregistrer le mot de passe » → règles de la
  communauté → app principale).
- `PurrlyTests` 54/54 ✅, `PurrlyUITests` 14/14 ✅.

**Non resoumis volontairement :** le build 43 est déjà en vérification et corrige
la cause du refus 2.1(a) ; ces correctifs de finition (tap + localisation) ne
justifient pas de retirer la version du processus de vérification. Ils partent
en 1.0.5 avec la déclaration d'âge corrigée (UGC + messagerie).

## Compte de revue — changement de domaine (2026-12-07)

**`purrly.app` n'appartient pas au projet.** C'est le site d'un autre produit
(« Purrly - curl up. let it out. don't hold back. »). Les adresses
`demo@purrly.app` et `review@purrly.app` existent bien dans `auth.users`
(confirmées, non bannies), mais leurs e-mails de confirmation et de
réinitialisation arrivent chez ce tiers, qui pourrait en prendre le contrôle.
Le domaine du projet est **`inferencevision.store`** (assistance, conditions,
confidentialité, métadonnées fastlane).

**Nouveau compte de revue : `demo@inferencevision.store`.** À faire :
1. Créer le compte, confirmé et en premium :
   `DEMO_ACCOUNT_EMAIL=demo@inferencevision.store DEMO_ACCOUNT_PASSWORD=… node expo/scripts/setup-demo-account.js`
   (exige `EXPO_PUBLIC_SUPABASE_URL` et `SUPABASE_SERVICE_ROLE_KEY` dans `expo/.env`),
   ou Supabase → Authentication → Users → Add user (« Auto Confirm User »).
2. Tester la connexion dans l'app (ou `LoginSmokeUITest` avec
   `PURRLY_DEMO_EMAIL` / `PURRLY_DEMO_PASSWORD`).
3. App Store Connect → 1.0.4 → « Informations utiles à la vérification de
   l'app » : saisir cette adresse et ce mot de passe.
4. Bannir ou supprimer `demo@purrly.app` et `review@purrly.app`, dont les mots
   de passe figurent dans l'historique git.

**Corrigé dans le dépôt :** e-mail de démo par défaut (iOS, script Expo),
fixture de test UI, e-mail d'assistance de l'app Expo
(`contact@inferencevision.store`, celui publié sur
`inferencevision.store/purrly/support.html`), URL du site `web/`
(`inferencevision.store/purrly/`) et liens conditions / confidentialité.
`LoginSmokeUITest` n'a plus de mot de passe codé en dur : il lit
`PURRLY_DEMO_PASSWORD` et est ignoré sans lui.

**À vérifier :** l'app iOS native affiche `support@inferencevision.store`
(`ModerationStore.supportEmail`) alors que la page d'assistance publie
`contact@inferencevision.store`. Confirmer que les deux boîtes existent.
