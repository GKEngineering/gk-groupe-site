"""Stop hook: block if a cached asset changed but no HTML page bumped its ?v= version.

Compares the working tree (uncommitted + unpushed commits) to origin/main.
"""
import json, re, subprocess, sys
sys.stdout.reconfigure(encoding="utf-8")

ASSETS = ["style.css", "espace-client.css", "espace-client.js", "consent.js", "vehicules.js", "supabase-config.js", "motion.min.js", "animations.js"]
PAGES = ["index.html", "espace-client.html", "confidentialite.html"]


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, encoding="utf-8").stdout


def missing_bumps(changed, page_diffs, page_sources):
    """Assets that changed, are referenced with ?v= by a page, and whose ?v= no page diff touches."""
    out = []
    for asset in changed:
        pat = re.escape(asset) + r"\?v="
        if not any(re.search(pat, src) for src in page_sources.values()):
            continue
        if not any(re.search(r"^\+.*" + pat, d, re.M) for d in page_diffs.values()):
            out.append(asset)
    return out


def main():
    data = json.load(sys.stdin) if not sys.stdin.isatty() else {}
    if data.get("stop_hook_active"):
        return  # already blocked once this turn; don't loop
    base = "origin/main"
    changed = [f for f in git("diff", base, "--name-only").split() if f in ASSETS]
    if not changed:
        return
    diffs = {p: git("diff", base, "--", p) for p in PAGES}
    sources = {}
    for p in PAGES:
        try:
            sources[p] = open(p, encoding="utf-8").read()
        except OSError:
            sources[p] = ""
    missing = missing_bumps(changed, diffs, sources)
    if missing:
        print(json.dumps({
            "decision": "block",
            "reason": "Version de cache oubliée : " + ", ".join(missing)
            + " a changé mais aucun ?v= n'a été mis à jour dans les pages HTML. "
            "Les visiteurs garderaient l'ancienne version. Mets à jour ?v= dans chaque page qui le charge.",
        }, ensure_ascii=False))


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        src = {"a.html": '<link href="style.css?v=1">'}
        assert missing_bumps(["style.css"], {"a.html": ""}, src) == ["style.css"]
        assert missing_bumps(["style.css"], {"a.html": '+<link href="style.css?v=2">'}, src) == []
        assert missing_bumps(["other.js"], {"a.html": ""}, src) == []
        print("ok")
    else:
        main()
