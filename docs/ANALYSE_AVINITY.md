# Analyse approfondie — Weekly Planner « Time Blocking » d'**Aviniti** (weeklyplanner.online, App Store id6444366476)

Date : 2026-12-05 · Cible du fork : **Agenda Libre** (`C:\Users\Super\agenda_libre`)

> Note : les pages App Store/Play bloquent l'accès automatisé ; l'analyse s'appuie
> sur les descriptifs officiels (fiches store, site weeklyplanner.online), les avis
> utilisateurs publiés et les comparatifs indépendants.

## 1. Identité du produit

- Éditeur : **Aviniti Kft.** — « Weekly Planner: notes schedule » (iOS id6444366476,
  présent aussi sur Android), site weeklyplanner.online.
- Positionnement : **planner hebdomadaire « façon carnet papier »** + time blocking :
  semaine entière à l'écran, tranches horaires, tâches à cocher, notes libres.
- Modèle : **freemium** — version gratuite fonctionnelle, **PRO** payant
  (achat unique à vie sur iOS historique, mais clones/éditions à abonnement
  récurrent signalés sur le Play Store, jusqu'à ~50 €/mois pour des clones).

## 2. Fonctionnalités officielles (fiche store)

| Domaine | Ce que fait l'app d'Aviniti |
|---|---|
| Vues | Semaine entière, **1 / 2 / 4 jours**, mois ; planning **toute l'année** ; numéro de semaine |
| Saisie | Événements datés, **créneaux horaires** (time blocking), tâches cochables, **notes libres** séparées, notes vocales, stylet tablette |
| Récurrence | Quotidien, hebdo, mensuel, annuel, dates exactes |
| Rappels | Notifications sonores |
| Recherche | Moteur par mots-clés sur les entrées |
| Copier/coller | Copier, coller, **transférer une tâche d'un jour à l'autre** |
| Personnalisation | Couleur de l'app, **polices**, couleur des cases, thème de page, premier jour de semaine (lundi/dimanche) |
| Sauvegarde | Auto-save ; **PRO** : iCloud, Google Cloud, autres appareils, save manuel/auto |
| Export | **PRO** : versions PDF personnalisables pour impression |
| Sécurité | **PRO** : verrouillage par mot de passe, Touch ID / Face ID |
| Widget | Widget d'accueil (avec bug « PRO » signalé sur le widget) |
| Langues | « de nombreuses langues » |

## 3. Avis utilisateurs — points forts

- « Vue semaine entière dès l'ouverture » — zéro friction, on voit la semaine d'un coup.
- Séparation tâches datées / bloc-notes libre : « on ne perd plus les idées en cours de route ».
- Personnalisation (couleurs, polices) : « l'app devient la tienne ».
- Achat unique « à vie » sur iOS (apprécié vs abonnements).

## 4. Avis utilisateurs — points faibles (constatés)

- **Sync mauvaise** : « Sync is very bad I can't sync », doublons, **écran tout blanc après synchro** (bug signalé en 8.8.9), pas de synchro Google fiable, import Google Agenda manuel.
- **Paywall** : thèmes/polices/mise en page/synchro/PDF/verrou = PRO ; clones Android à abonnement abusif.
- **Navigation rigide** : défilement parfois bloqué à quelques semaines ; widget qui ne revient pas à aujourd'hui.
- **Saisie horaire peu pratique** sur téléphone (créneaux 15/30 min peu maniables).
- **Récurrence « dates exactes »** limitée : pas de règles fines type « 2e mardi du mois ».
- **Écran noir au lancement** signalé après paiement annuel sur nouvel appareil.
- Compte/connexion nécessaires pour la synchro (donc tracking potentiel).

## 5. Notre proposition de fork — « Agenda Libre »

Même ADN (semaine façon papier + time blocking + code couleur), mais **libre (MIT),
100 % gratuit, hors-ligne d'abord, sans compte** — et optimisé sur chaque point faible
ci-dessus :

| Point Aviniti | Notre optimisation |
|---|---|
| Vue semaine 7/4/2/1 jours | ✅ + **bandeau de rectangles colorés par jour** (couleur personnalisable jour par jour) + **vue Année** en mini-rectangles (plusieurs semaines d'un coup) |
| Tranches horaires (time blocking) | ✅ timeline 24 h, **tap sur l'heure = création directe** à cette heure |
| Tâches cochables | ✅ + **emoji au choix**, cochée = barrée et renvoyée en bas |
| Notes libres | ✅ onglet Notes dédié, cochable, supprimable par balayage |
| Transférer d'un jour à l'autre | ✅ **glisser-déposer** entre colonnes + « Déplacer… » |
| Récurrence | ✅ quotidienne/hebdo/mensuelle/annuelle **+ « 2e mardi du mois », dernier vendredi, fin après N fois ou à une date** |
| Rappels | ✅ notifications locales 5 min → 1 jour, replanifiées à chaque modif |
| Recherche | ✅ plein texte titres + notes, résultats datés cliquables |
| Couleurs / polices / thèmes | ✅ **tout gratuit** : panneau couleur façon GIMP (HSV, hex, RVB, pipette écran en web), 9 thèmes papier + sombre auto + couleur libre, **palettes copiées de GIMP/MyPaint (.gpl, GPL)**, police au choix, taille 85–140 % |
| Code couleur des jours | ✅ **7 rectangles colorés personnalisables individuellement** (Aviniti n'a pas ce niveau) |
| Export PDF (PRO) | ✅ **gratuit** : PDF A4 paysage, bandeaux colorés par jour, cases à cocher + **export PNG de la semaine** (menu ⋮) |
| Verrouillage (PRO) | ✅ **gratuit** : PIN 4 chiffres + biométrie (empreinte / Windows Hello) |
| Sync iCloud/Google (PRO, buggy) | ✅ **aucun serveur, zéro doublon** : sauvegarde JSON complète + **import/export .ics sans doublons (UID)** — synchro manuelle fiable avec Google/Apple/Outlook |
| Widget | 🔜 roadmap (home_widget Android) |
| Mot de passe / biométrie | ✅ fait (gratuit) |
| Compte requis | ❌ jamais : 100 % local (SharedPreferences), rien ne sort de l'appareil |
| Prix | **0 €, pour toujours, MIT** |

## 6. Différences structurelles (pourquoi c'est mieux)

1. **Libre & auditable** : code source MIT, aucune télémétrie, aucun tracker, RGPD trivial.
2. **Hors-ligne d'abord** : fonctionne sans réseau ; la synchro est un export/import volontaire et fiable.
3. **Rien n'est verrouillé** : chaque fonction « PRO » d'Aviniti existe gratuitement ici.
4. **Multi-plateforme natif** : Android + Windows + Web depuis une seule base de code.
5. **Code couleur des jours** poussé plus loin que l'original (bandeau + année + cartes teintées).

Voir `docs/PLAN_FORK_WICKELY.md` pour la matrice d'implémentation (tout est ✅ sauf widget + multi-plannings en roadmap).

## Restyle « copie conforme » (d'après les vrais screenshots du Play Store)

- Jours : LUN rouge, MAR orange, MER jaune, JEU vert, VEN vert kaki sombre, SAM bleu, DIM violet (pastille « LUN » + « 20 nov »).
- Fond sombre = noir profond ; accent violet par défaut (contours, boutons).
- Grille time-blocking de 8 h à 0 h (réglable 0/6/8/12 h) : toute la plage visible d'un coup (hauteur d'heure adaptative), cases à fine bordure de la couleur du jour + petit point.
- Blocs pleins superposés (heure début / titre / heure fin), drag vertical + poignée d'étirement, snap 15/30/60.
- Vues 7 j / 5 j (lun–ven) / VSD (ven–dim) / week-end (sam–dim).
- Panneau bas RÉPARTITION / TÂCHES / OBJECTIFS (gratuit, pas de paywall) : tâches en chips colorées à glisser sur la grille, répartition par catégorie avec barres, objectifs de semaine.
- Bandeau de répartition au-dessus de la grille (pastilles « Pro · 6 h »).
