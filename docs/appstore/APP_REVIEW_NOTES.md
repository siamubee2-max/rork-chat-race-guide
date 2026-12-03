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
   confirmé, non banni dans `auth.users`).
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
