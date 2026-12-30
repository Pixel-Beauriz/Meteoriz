# Stündlicher Datenabruf mit Cloudflare

Ein kleiner Cloudflare Worker startet jede Stunde um Viertel nach den Abruf «Update forecast data» auf GitHub. Der Zeitplan von GitHub bleibt als Reserve aktiv.

Halte die Reihenfolge ein: Der Zeitplan kommt zuletzt, sonst schlagen die ersten Läufe fehl. Die Oberflächen sind englisch, einzelne Beschriftungen können leicht abweichen.

## 1. Bei Cloudflare anmelden

1. Öffne <https://dash.cloudflare.com> und wähle die Anmeldung mit Apple. Gibt es noch kein Konto, wird es dabei angelegt.
2. Der Gratis-Tarif (Free) genügt. Eine Domain brauchst du nicht. Fragt Cloudflare danach, überspringe den Schritt.

## 2. Worker anlegen

1. Öffne links **Workers & Pages** und wähle **Create application**.
2. Wähle die Vorlage **Hello World**, gib als Namen `meteoriz-cron` ein und klicke auf **Deploy**.
3. Klicke auf **Edit code**.
4. Lösche den ganzen Beispielcode, füge den Inhalt von `worker.js` aus diesem Ordner ein und klicke auf **Deploy**.

Die Worker-Adresse im Browser zeigt danach einen Fehler. Das ist richtig so: Der Worker reagiert nur auf den Zeitplan.

## 3. Schlüssel auf GitHub erstellen

1. Öffne <https://github.com/settings/personal-access-tokens/new>.
2. **Token name:** `meteoriz-cron`
3. **Resource owner:** `Pixel-Beauriz`
4. **Expiration:** ein Jahr. Trage dir das Ablaufdatum gleich in den Kalender ein.
5. **Repository access:** **Only select repositories**, dann nur `Meteoriz` auswählen.
6. **Permissions:** unter den Repository-Rechten **Actions** hinzufügen und auf **Read and write** stellen. Sonst nichts ändern.
7. Klicke auf **Generate token** und kopiere den Schlüssel. GitHub zeigt ihn nur einmal.

Der Schlüssel ist wie ein Passwort. Er gehört nur in Schritt 4, nicht in eine Datei, eine Mail oder einen Chat.

## 4. Schlüssel bei Cloudflare eintragen

1. Öffne den Worker `meteoriz-cron` und dort **Settings**.
2. Klicke unter **Variables and Secrets** auf **Add**.
3. **Type:** **Secret**
4. **Variable name:** `GITHUB_TOKEN` (genau so geschrieben)
5. **Value:** den Schlüssel einfügen, dann **Deploy**.

## 5. Zeitplan einschalten

1. Bleibe in den **Settings** des Workers und suche den Bereich **Triggers** oder **Trigger Events**.
2. Füge einen **Cron Trigger** hinzu und gib diesen Ausdruck ein:

   ```
   15 * * * *
   ```

3. Speichere.

## 6. Kontrollieren

- Bis der Zeitplan aktiv ist, können 15 Minuten vergehen. Der erste Lauf kommt beim nächsten Viertel nach danach.
- **Auf GitHub:** Unter <https://github.com/Pixel-Beauriz/Meteoriz/actions> erscheint jede Stunde ein Lauf mit dem Hinweis «Manually run».
- **Bei Cloudflare:** **Settings** > **Trigger Events** > **View events**. Die Liste kann anfangs 30 Minuten hinterherhinken.

## Wenn etwas nicht klappt

| Meldung bei Cloudflare | Ursache | Lösung |
|---|---|---|
| Secret GITHUB_TOKEN fehlt | Name falsch oder nicht gespeichert | Schritt 4 wiederholen |
| GitHub antwortet mit 401 | Schlüssel falsch oder abgelaufen | Schritte 3 und 4 wiederholen |
| GitHub antwortet mit 403 oder 404 | `Meteoriz` ist beim Schlüssel nicht ausgewählt, oder das Recht **Actions** steht nicht auf **Read and write** | Beides in Schritt 3 prüfen |

## Schlüssel erneuern (einmal im Jahr)

Schritt 3 wiederholen und den neuen Schlüssel beim bestehenden Secret `GITHUB_TOKEN` eintragen. Code und Zeitplan bleiben unverändert. Bis dahin liefert der Zeitplan von GitHub weiter Daten, nur seltener.

## Abschalten

Den Cron Trigger in den **Settings** des Workers löschen und den Schlüssel auf GitHub widerrufen.
