# Plan — Fork libre et optimisé de Wickely Planner

Objectif : **toutes les fonctionnalités de Wickely Planner**, optimisées chacune,
et **100 % gratuites / libres (MIT)** — aucun paywall, aucun abonnement, aucun compte.

## Matrice feature-par-feature

| Fonction Wickely | Agenda Libre | Optimisation / angle libre | Statut |
|---|---|---|---|
| Vue semaine papier (7/4/2/1 jours) | ✅ | + cartes teintées par couleur de jour, + bandeau rectangles | fait |
| Vue jour (timeline horaire) | ✅ | tap sur l'heure = création directe | fait |
| Vue mois | ✅ | pastilles couleur par jour | fait |
| Vue année (mini-rectangles multi-semaines) | ✅ | tap = ouvrir le jour | fait |
| Bandeau semaine : petits rectangles colorés/jour | ✅ | couleur **par jour** personnalisable (hex/pipette) | fait |
| Code couleur catégories + événements | ✅ | panneau couleur complet HSV/hex/RVB/pipette/récentes | fait |
| Tâches à cocher | ✅ | + **emoji au choix** devant la tâche | ✅ fait |
| Notes « à ne pas oublier » | ✅ | onglet dédié, cochable, balayage | fait |
| Récurrence (jour/semaine/mois/année, « 2e mardi »…) | ✅ | + fin après N fois ou à une date | fait |
| Rappels notifications | ✅ | 5 min → 1 jour, replanifiés auto | fait |
| Recherche | ✅ | plein texte titres + notes | fait |
| Thèmes de page, mode sombre | ✅ | 9 thèmes + variante sombre auto + couleur libre | fait |
| **Choix de police** | ✅ | **à faire** : système / serif / monospace / cursive | ✅ fait |
| **Verrouillage (mot de passe / biométrie)** — Pro chez Wickely | ✅ | **à faire, gratuit** : PIN 4 chiffres + empreinte/Windows Hello | ✅ fait |
| **Export PDF imprimable de la semaine** — Pro chez Wickely | ✅ | **à faire, gratuit** : PDF A4 paysage, couleurs des jours, cases à cocher | ✅ fait |
| **Partager la semaine en image (PNG)** | ✅ | **à faire** : capture de la vue semaine en PNG | ✅ fait |
| Export/import calendrier (.ics) | ✅ | import **sans doublons** (UID) — mieux que Wickely | fait |
| Sauvegarde complète JSON | ✅ | restauration en 1 tap | fait |
| Synchronisation cloud (iCloud/Google) — Pro, avec doublons | ✅✅ | **mieux** : 100 % local, zéro serveur, zéro doublon ; export/import manuel fiable | fait (choix libre) |
| Glisser-déposer / déplacer / copier | ✅ | drag & drop entre jours + « Déplacer… » | fait |
| Raccourcis clavier (desktop) | ✅ | Ctrl+N/F/1..6/←/→ | fait |
| Objectifs de la semaine | ✅ | case « goals » façon papier | fait |
| Widget accueil (Android) | ✅ | home_widget — **roadmap** | roadmap |
| Plusieurs plannings séparés | ✅ | roadmap (profils de sauvegarde JSON) | roadmap |

## Ordre d'implémentation retenu

1. Emoji sur les tâches (rapide, très « planner »)
2. Choix de police dans les réglages
3. Export PDF de la semaine (gratuit)
4. Export PNG de la semaine
5. Verrouillage PIN/biométrie (gratuit)
6. (roadmap) widget Android, multi-plannings
