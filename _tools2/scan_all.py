import re, glob, io, sys
sys.path.insert(0, '_tools2')
from lex import string_spans

# mots français typiques de l'UI (minuscules, avec espace ou pas)
WORDS = re.compile(r"\b(semaine|ajout|ajouté|rapide|rappel|rappel(s)?|fin|début|catégorie|produit|liste|tâche|événement|objectif|routine|facture|anniversaire|modifier|supprimer|ouvrir|fermer|choisir|enregistrer|annuler|valider|aucun|rien|tout|tous|heure|heures|jour|jours|min|minutes|planning|agenda|vue|mois|année|recherche|rechercher|réglage|réglages|paramètre|option|options|compte|profil|invité|moi|partage|partager|commentaire|note|notes|visio|lien|appel|réunion|appel|sport|lecture|travail|ménage|courses|épicerie|coiffeur|shopping|rdv|piscine|divers|famille|santé|loisirs|perso|pro|bonjour|bonsoir|matin|soir|midi|aujourd'hui|hier|demain|semaine|colonne|colonnes|calendrier|bloc|blocs|créneau|durée|début|fin|avant|après|dans|jusqu'à|jusqu’au|pour|avec|sans|chez|vers|sur|sous|dans|de|des|du|la|le|les|un|une|et|ou|est|sont|être|avoir|faire|voir|mettre|prendre|donner|aller|venir|passer|lancer|démarrer|arrêter|activer|désactiver|cocher|décocher|glisser|appuyer|tapoter|cliquer|sélectionner|ajoute|ajoutons|crée|créer|dupliquer|déplacer|copier|coller|importer|exporter|envoyer|recevoir|attendre|reprendre|terminer|valider|confirmer|annuler|oui|non|peut-être|jamais|toujours|ici|là|maintenant|bientôt|prochain|dernier|premier|nouveau|ancien|plein|vide|complet|complète|ouvert|fermée|actif|inactive|connecté|déconnecté|en ligne|hors ligne|gratuit|local|distant|privé|public|sécurisé|disponible|indisponible|occupé|libre|chargé|léger|lourd|rapide|lent|doux|fort|clair|sombre|chaud|froid|beau|joli|moche|erreur|succès|attention|info|alerte|question|réponse|problème|solution|merci|bienvenue|aide|aider|exemple|exemples|modèle|modèles|type|types|style|styles|thème|thèmes|couleur|couleurs|son|sons|image|images|photo|photos|fichier|fichiers|dossier|répertoire|taille|zoom|texte|police|langue|drapeau|heure|date|semaine|numéro|code|pin|mot de passe|email|adresse|téléphone|nom|prénom|anniversaire|naissance|joyeux|fête|vacances|voyage|transport|maison|appart|porte|fenêtre|clé|serrure|alarme|réveil|sonnerie|notification|rappel|objectif|but|résultat|progrès|statistique|graphique|tableau|grille|colonne|ligne|case|cellule|bandeau|onglet|page|écran|fenêtre|boîte|dialogue|bulle|infobulle|astuce|conseil|message|alerte|banner|bande)\b", re.I)

SKIP = ('lib/i18n', 'lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart',
        'lib/dev_jargon.dart', 'lib/assistant/ai_client.dart', 'lib/geo/timezone_regions.dart')
LOGPAT = re.compile(r'^[a-zA-Z_][a-zA-Z0-9_ ]*:\s')

out = io.open('_tools2/scan_all.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith(SKIP[:1]) or f in SKIP[1:]:
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = string_spans(src)
    for a, b, q, ia, ib in spans:
        if any(com[k] for k in range(a, min(b, len(com)))):
            continue
        inner = src[ia:ib]
        pre = src[max(0, a-3):a]
        if pre.endswith('T('):
            continue
        if inner.startswith('[') or inner.startswith('^'):
            continue
        if LOGPAT.match(inner):
            continue
        line_start = src.rfind('\n', 0, a) + 1
        nl = src.find('\n', a)
        line = src[line_start: nl if nl != -1 else len(src)]
        if 'debugPrint' in line or 'print(' in line or 'log.' in line:
            continue
        # masque les parties déjà dans ${T('...')}
        stripped = re.sub(r"\$\{T\('[^']*'\)\}", '', inner)
        m = WORDS.search(stripped)
        if not m:
            continue
        total += 1
        out.write('%s:%d\t%s\n' % (f, src[:a].count('\n') + 1, inner[:150]))
out.close()
print('candidats restants:', total)
