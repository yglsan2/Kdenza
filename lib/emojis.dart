/// ============================================================================
/// Palette d'emojis de Kdenza, organisée par catégories avec filtre à puces.
/// Les emojis récemment utilisés remontent en premier (« Récents »),
/// persistés dans les réglages ([PlannerSettings.recentEmojis]).
/// ============================================================================

/// Catégories d'emojis : nom affiché sur la puce → emojis de la catégorie.
const emojiCategories = <String, List<String>>{
  'Travail': ['⭐', '💼', '💻', '📚', '📝', '🗂️', '📊', '📈', '✉️', '📞', '🧑‍💼', '👔', '🎯', '💡', '🧠'],
  'Quotidien': ['🍽️', '☕', '🍵', '🍺', '🍷', '🧃', '🍞', '🧀', '🍎', '🥗', '🍕', '🍔', '🍩', '🍪', '🧁', '🥐', '🍫'],
  'Santé & sport': ['💊', '🩹', '🧴', '🪥', '🚿', '🏥', '🩺', '💉', '🧘', '🏃', '🚶', '🚴', '🏋️', '🤸', '⚽', '🏀', '🎾', '🏐'],
  'Loisirs': ['🎮', '🎲', '🃏', '🎵', '🎸', '🎹', '🥁', '🎤', '🎬', '📺', '🎧', '🎨', '🧵', '🪡', '📷', '🎥', '🪄'],
  'Voyage & objets': ['✈️', '🚗', '🚕', '🚌', '🚑', '🚒', '🚜', '🛵', '🚲', '🧳', '🗺️', '🏖️', '⛰️', '🏕️', '🌋', '🏰', '🗼', '🌉'],
  'Fêtes': ['🎁', '🎂', '🍾', '🎉', '🎊', '🎈', '🎏', '🎃', '🎄', '🕎', '🪔', '🎗️', '🏆', '🥇', '🥈', '🥉', '🎖️', '🎫', '🎟️'],
  'Nature & animaux': ['🌱', '🌿', '🌳', '🌻', '🌹', '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🦁', '🐸', '🐵', '🦄', '🐝', '🦋', '🐢'],
  'Smileys': ['😊', '😄', '😁', '🤣', '😂', '😉', '😍', '🤩', '😎', '🤔', '😴', '🤯', '👍', '🙏', '👏', '💪', '🫶', '🤝', '✌️', '👋'],
  'Cœurs & symboles': ['❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '💔', '❣️', '💕', '✨', '🔥', '❄️', '🌧️', '☀️', '🌙', '⚡', '🚨', '✅', '❌', '❓', '❗', '💯', '🔒', '🔓'],
};

/// Liste plate de tous les emojis (pour la recherche éventuelle).
final allEmojis = <String>[
  for (final l in emojiCategories.values) ...l,
];

/// Ajoute [emoji] en tête des récents (max [max] conservés, sans doublon).
List<String> pushRecentEmoji(List<String> recent, String emoji, {int max = 12}) {
  final out = [emoji, ...recent.where((e) => e != emoji)];
  return out.length > max ? out.sublist(0, max) : out;
}

/// ============================================================================
/// Extraction d'un emoji en TÊTE de chaîne.
///
/// On n'utilise PAS `\p{Emoji}` seul : cette propriété inclut les chiffres
/// ASCII (0-9, #, *) — « 18h » serait sinon pris pour un emoji « 1 ».
/// On cible les vrais pictos (plages Unicode + drapeaux + ZWJ + FE0F + keycap).
/// ============================================================================
final RegExp leadingEmojiRegExp = RegExp(
  r'^((?:[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{1F1E6}-\u{1F1FF}])(?:\uFE0F|\u20E3|\u200D|[\u{1F1E6}-\u{1F1FF}]|\p{Emoji_Modifier}|[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}])*)\s*',
  unicode: true,
);

/// Découpe [text] : retourne (emoji en tête ou null, reste du texte sans cet emoji).
(String?, String) splitLeadingEmoji(String text) {
  final t = text.trimLeft();
  final m = leadingEmojiRegExp.firstMatch(t);
  if (m == null || m.group(1) == null) return (null, text.trim());
  return (m.group(1), t.substring(m.end).trim());
}

/// Retire l'emoji éventuellement présent en tête de [text].
String stripLeadingEmoji(String text) => splitLeadingEmoji(text).$2;
