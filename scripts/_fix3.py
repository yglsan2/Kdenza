import io
p = 'android/app/src/main/AndroidManifest.xml'
s = io.open(p, encoding='utf-8', newline='').read()
s = s.replace('<manifest xmlns:android="http://schemas.android.com/apk/res/android">',
'''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- Rappels locaux de l'agenda (aucune donnée ne sort du téléphone) -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>''')
s = s.replace('android:label="agenda_libre"', 'android:label="Agenda Libre"')
io.open(p, 'w', encoding='utf-8', newline='').write(s)
print('manifest ok')
