"""PostToolUse hook: after editing supabase/*.sql, remind that it must be run in Supabase."""
import json, re, sys
sys.stdout.reconfigure(encoding="utf-8")

data = json.load(sys.stdin)
path = (data.get("tool_input") or {}).get("file_path", "").replace("\\", "/")
if re.search(r"(^|/)supabase/[^/]+\.sql$", path):
    msg = (f"{path.split('/')[-1]} modifié : ce SQL n'est PAS appliqué automatiquement. "
           "Il faut l'exécuter dans Supabase > SQL Editor (ou via le MCP Supabase), sinon la base reste à l'ancienne version.")
    print(json.dumps({
        "systemMessage": msg,
        "hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": msg + " Dis-le à l'utilisateur."},
    }, ensure_ascii=False))
