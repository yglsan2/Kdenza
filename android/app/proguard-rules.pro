# Kdanza — règles R8 / shrinker de resources.
#
# Les sonneries d'alarme embarquées (android/app/src/main/res/raw/*.wav) sont
# référencées UNIQUEMENT par nom depuis Dart (RawResourceAndroidNotificationSound
# dans flutter_local_notifications) : le resource shrinker ne voit aucune
# référence statique R.raw.xxx et les supprimerait. On garde donc toutes les
# classes R (champs = ressources) pour conserver res/raw.
-keep class **.R$* { *; }
-keep class **.R$raw { *; }
