// Stösst stündlich den GitHub-Abruf "Update forecast data" an.
//
// Läuft als Cloudflare Worker mit Cron Trigger "15 * * * *".
// Braucht ein Secret namens GITHUB_TOKEN (siehe ANLEITUNG.md).
// Hat absichtlich keinen fetch-Handler: Sonst könnte jeder, der die
// öffentliche Worker-Adresse kennt, Abrufe auslösen.

const DISPATCH_URL =
  "https://api.github.com/repos/Pixel-Beauriz/Meteoriz/actions/workflows/update-forecast-data.yml/dispatches";

export default {
  async scheduled(controller, env, ctx) {
    if (!env.GITHUB_TOKEN) {
      throw new Error("Secret GITHUB_TOKEN fehlt (Settings > Variables and Secrets)");
    }

    const res = await fetch(DISPATCH_URL, {
      method: "POST",
      headers: {
        Accept: "application/vnd.github+json",
        Authorization: `Bearer ${env.GITHUB_TOKEN.trim()}`,
        "Content-Type": "application/json",
        "User-Agent": "forecast-cron-worker",
      },
      body: JSON.stringify({ ref: "master" }),
    });

    // Fehler werfen, damit der Lauf bei Cloudflare als fehlgeschlagen erscheint.
    if (!res.ok) {
      throw new Error(`GitHub antwortet mit ${res.status}: ${(await res.text()).slice(0, 300)}`);
    }
    console.log(`Abruf angestossen (${res.status})`);
  },
};
