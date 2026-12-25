#!/bin/sh
# todo.sh - manage a durable YAML todo list (canonical subset).
# POSIX sh + core utilities only.

set -eu

usage() {
  cat >&2 <<'EOF'
Usage: todo.sh [--file PATH] <command> [args]

Commands:
  init
  add --title TEXT [--priority low|medium|high] [--depends-on 1,2] [--notes TEXT] [--blocked-reason TEXT] [--status STATUS]
  list [--status STATUS] [--ready] [--blocked-deps]
  next
  show ID
  start ID [--force]
  done ID
  block ID --reason TEXT
  unblock ID
  edit ID [--title TEXT] [--priority P] [--depends-on 1,2|none] [--notes TEXT] [--blocked-reason TEXT] [--status S]
  remove ID [--force]
  validate
EOF
  exit 2
}

err() {
  printf '%s\n' "todo.sh: $*" >&2
  exit 1
}

warn() {
  printf '%s\n' "todo.sh: $*" >&2
}

# --- arg parsing (global) ---
FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --file)
      [ $# -ge 2 ] || err "--file requires a path"
      FILE=$2
      shift 2
      ;;
    --file=*)
      FILE=${1#--file=}
      shift
      ;;
    -h|--help)
      usage
      ;;
    --)
      shift
      break
      ;;
    -*)
      break
      ;;
    *)
      break
      ;;
  esac
done

[ $# -ge 1 ] || usage
CMD=$1
shift

resolve_file() {
  if [ -n "$FILE" ]; then
    printf '%s\n' "$FILE"
    return
  fi
  for cand in todo.yaml todos.yaml .todo.yaml todo.yml; do
    if [ -f "$cand" ]; then
      printf '%s\n' "$cand"
      return
    fi
  done
  printf '%s\n' "todo.yaml"
}

TODO_FILE=$(resolve_file)

today() {
  date +%Y-%m-%d
}

is_int() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

is_status() {
  case "$1" in
    pending|in_progress|done|blocked) return 0 ;;
    *) return 1 ;;
  esac
}

is_priority() {
  case "$1" in
    low|medium|high) return 0 ;;
    *) return 1 ;;
  esac
}

escape_yaml_string() {
  # Reads first arg as raw string, outputs escaped content (without surrounding quotes)
  # Converts backslash, double quote, tab, CR, and newline to escapes.
  printf '%s' "$1" | awk '
    BEGIN { ORS="" }
    {
      gsub(/\\/, "\\\\")
      gsub(/"/, "\\\"")
      gsub(/\t/, "\\t")
      gsub(/\r/, "\\r")
      if (NR > 1) printf "\\n"
      printf "%s", $0
    }
    END { }
  '
}

quote_yaml_string() {
  escaped=$(escape_yaml_string "$1")
  printf '"%s"' "$escaped"
}

normalize_depends() {
  # input: "" or "none" or "1,2, 3" or "[1,2]" ; output: "1,2,3" (no spaces) or ""
  raw=$1
  # strip brackets/spaces
  raw=$(printf '%s' "$raw" | tr -d '[] ' )
  if [ -z "$raw" ] || [ "$raw" = "none" ]; then
    printf '%s' ""
    return
  fi
  # validate comma-separated ints
  oldifs=$IFS
  IFS=','
  ok=1
  out=""
  for part in $raw; do
    if ! is_int "$part"; then
      ok=0
      break
    fi
    if [ -z "$out" ]; then
      out=$part
    else
      out="$out,$part"
    fi
  done
  IFS=$oldifs
  [ "$ok" -eq 1 ] || return 1
  printf '%s' "$out"
}

deps_to_yaml() {
  norm=$(normalize_depends "$1") || return 1
  if [ -z "$norm" ]; then
    printf '%s' "[]"
  else
    # convert 1,2,3 to [1, 2, 3]
    printf '%s' "$norm" | awk -F',' '{
      printf "["
      for (i=1; i<=NF; i++) {
        if (i>1) printf ", "
        printf "%s", $i
      }
      printf "]"
    }'
  fi
}

require_file() {
  [ -f "$TODO_FILE" ] || err "todo file not found: $TODO_FILE (run 'init' first)"
}

atomic_write() {
  src=$1
  dst=$2
  dir=$(dirname "$dst")
  tmp=$(mktemp "$dir/.todo.XXXXXX") || err "failed to create temp file"
  cat "$src" > "$tmp" || { rm -f "$tmp"; err "failed to write temp file"; }
  mv "$tmp" "$dst" || { rm -f "$tmp"; err "failed to move temp file into place"; }
}

# --- awk core ---
# The awk program reads canonical YAML and can emit TSV / canonical YAML / reports.
# We embed it as functions via shell heredocs.

awk_validate() {
  # prints errors to stderr; exits 0 if ok
  awk '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function err(msg) { print "todo.sh: " msg > "/dev/stderr"; ok=0 }
  function is_int(v) { return v ~ /^[0-9]+$/ }
  function is_date(v) { return v ~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/ }
  function is_status(v) { return (v=="pending"||v=="in_progress"||v=="done"||v=="blocked") }
  function is_priority(v) { return (v=="low"||v=="medium"||v=="high") }
  function strip_quotes(s) {
    if (s ~ /^".*"$/) { sub(/^"/,"",s); sub(/"$/,"",s); return s }
    return "\001UNQUOTED\001" s
  }
  function parse_dep_list(s,    inner, n, a, i, v) {
    dep_count[cur]=""
    delete dep_list[cur]
    s = trim(s)
    if (s == "[]") { dep_count[cur]=0; return 1 }
    if (s !~ /^\[.*\]$/) return 0
    inner = s
    sub(/^\[/,"",inner); sub(/\]$/,"",inner)
    inner = trim(inner)
    if (inner == "") { dep_count[cur]=0; return 1 }
    n = split(inner, a, ",")
    dep_count[cur]=0
    for (i=1; i<=n; i++) {
      v = trim(a[i])
      if (!is_int(v)) return 0
      dep_list[cur, dep_count[cur]] = v + 0
      dep_count[cur]++
    }
    return 1
  }
  function finish_task(    i, d) {
    if (cur == "") return
    # validation only; order/seen handled at id-line
    if (title[cur] == "") err("missing title for id " cur)
    if (status[cur] == "") err("missing status for id " cur)
    else if (!is_status(status[cur])) err("invalid status for id " cur ": " status[cur])
    if (priority[cur] == "") err("missing priority for id " cur)
    else if (!is_priority(priority[cur])) err("invalid priority for id " cur ": " priority[cur])
    if (!has_deps[cur]) { dep_count[cur]=0 }
    if (created[cur] == "" || !is_date(created[cur])) err("missing/invalid created date for id " cur)
    if (updated[cur] == "" || !is_date(updated[cur])) err("missing/invalid updated date for id " cur)
    # dep refs checked later
  }
  BEGIN { ok=1; cur=""; norder=0; in_tasks=0 }
  /^[ \t]*#/ { next }
  /^[ \t]*$/ { next }
  /^tasks:[ \t]*\[\][ \t]*$/ { in_tasks=1; next }
  /^tasks:[ \t]*$/ { in_tasks=1; next }
  /^[ \t]*- id:[ \t]*/ {
    finish_task()
    cur = $0
    sub(/^[ \t]*- id:[ \t]*/, "", cur)
    cur = trim(cur)
    if (!is_int(cur)) { err("invalid id: " cur); cur="BAD" NR }
    cur = cur + 0
    if (cur in seen_id) { err("duplicate id: " cur) }
    seen_id[cur]=1
    order[++norder]=cur
    has_deps[cur]=0; title[cur]=""; status[cur]=""; priority[cur]=""; blocked_reason[cur]=""; notes[cur]=""; created[cur]=""; updated[cur]=""; dep_count[cur]=0
    next
  }
  cur != "" && /^[ \t]+[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/ {
    line=$0
    sub(/^[ \t]+/, "", line)
    key=line; sub(/:.*/, "", key)
    val=line; sub(/^[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/, "", val)
    val=trim(val)
    if (key=="title") {
      q=strip_quotes(val); if (q ~ /^\001UNQUOTED\001/) err("title must be a double-quoted string for id " cur); else { sub(/^\001UNQUOTED\001/,"",q); title[cur]=q }
    } else if (key=="status") {
      status[cur]=val
    } else if (key=="priority") {
      priority[cur]=val
    } else if (key=="depends_on") {
      has_deps[cur]=1
      if (!parse_dep_list(val)) err("invalid depends_on for id " cur ": " val)
    } else if (key=="blocked_reason") {
      q=strip_quotes(val); if (q ~ /^\001UNQUOTED\001/) err("blocked_reason must be a double-quoted string for id " cur); else { sub(/^\001UNQUOTED\001/,"",q); blocked_reason[cur]=q }
    } else if (key=="notes") {
      q=strip_quotes(val); if (q ~ /^\001UNQUOTED\001/) err("notes must be a double-quoted string for id " cur); else { sub(/^\001UNQUOTED\001/,"",q); notes[cur]=q }
    } else if (key=="created") {
      created[cur]=val
    } else if (key=="updated") {
      updated[cur]=val
    } else {
      # unknown scalar field - allowed
    }
    next
  }
  {
    if (in_tasks || cur!="") err("malformed line: " $0)
    else err("unexpected line outside tasks: " $0)
  }
  END {
    finish_task()
    if (!in_tasks) err("missing top-level 'tasks:'")
    # dep existence + self deps
    for (i=1; i<=norder; i++) {
      id=order[i]
      for (j=0; j<dep_count[id]; j++) {
        d=dep_list[id,j]
        if (d == id) err("self-dependency for id " id)
        if (!(d in seen_id)) err("missing dependency id " d " referenced by id " id)
      }
    }
    # cycle detection (DFS)
    # states: 0 unvisited,1 visiting,2 done
    for (i=1; i<=norder; i++) state[order[i]]=0
    for (i=1; i<=norder; i++) {
      if (state[order[i]]==0) {
        sp=0
        sp++; stack[sp]=order[i]; ptr[sp]=0; state[order[i]]=1
        while (sp>0) {
          u=stack[sp]; p=ptr[sp]
          if (p < dep_count[u]) {
            vtx=dep_list[u,p]; ptr[sp]=p+1
            if (state[vtx]==1) { err("dependency cycle detected involving id " vtx); state[vtx]=2 }
            else if (state[vtx]==0) { sp++; stack[sp]=vtx; ptr[sp]=0; state[vtx]=1 }
          } else {
            state[u]=2; sp--
          }
        }
      }
    }
    if (!ok) exit 1
  }
  ' "$1"
}

awk_emit_yaml() {
  # Emits canonical YAML for all tasks.
  awk '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function is_int(v) { return v ~ /^[0-9]+$/ }
  function strip_quotes(s) { if (s ~ /^".*"$/) { sub(/^"/,"",s); sub(/"$/,"",s) } return s }
  function parse_dep_list(s,    inner, n, a, i, v) {
    dep_count[cur]=""; delete dep_list[cur]
    s=trim(s)
    if (s=="[]") { dep_count[cur]=0; return 1 }
    inner=s; sub(/^\[/,"",inner); sub(/\]$/,"",inner); inner=trim(inner)
    if (inner=="") { dep_count[cur]=0; return 1 }
    n=split(inner,a,","); dep_count[cur]=0
    for (i=1;i<=n;i++){ v=trim(a[i]); if(!is_int(v)) return 0; dep_list[cur,dep_count[cur]]=v+0; dep_count[cur]++ }
    return 1
  }
  function finish_task() {
    if (cur=="") return
    if (!(cur in seen)) { seen[cur]=1; order[++norder]=cur }
    if (!has_deps[cur]) dep_count[cur]=0
  }
  function q(s,    out,i,c) {
    out="\""
    for (i=1; i<=length(s); i++) {
      c = substr(s,i,1)
      if (c == "\\") out = out "\\\\"
      else if (c == "\"") out = out "\\\""
      else if (c == "\n") out = out "\\n"
      else if (c == "\t") out = out "\\t"
      else if (c == "\r") out = out "\\r"
      else out = out c
    }
    out = out "\""
    return out
  }
  function print_dep(id,    i) {
    printf "    depends_on: ["
    for (i=0; i<dep_count[id]; i++) { if (i>0) printf ", "; printf "%s", dep_list[id,i] }
    printf "]\n"
  }
  BEGIN { cur=""; norder=0 }
  /^[ \t]*$/ { next }
  /^tasks:[ \t]*\[\][ \t]*$/ { next }
  /^tasks:[ \t]*$/ { next }
  /^[ \t]*- id:[ \t]*/ {
    finish_task()
    cur=$0; sub(/^[ \t]*- id:[ \t]*/, "", cur); cur=trim(cur)+0
    has_deps[cur]=0; title[cur]="\"\""; status[cur]="pending"; priority[cur]="medium"; blocked_reason[cur]="\"\""; notes[cur]="\"\""; created[cur]=""; updated[cur]=""; dep_count[cur]=0; unknown_count[cur]=0
    next
  }
  cur != "" && /^[ \t]+[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/ {
    line=$0; raw=line; sub(/^[ \t]+/, "", line)
    key=line; sub(/:.*/, "", key)
    val=line; sub(/^[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/, "", val); val=trim(val)
    if (key=="title") title[cur]=val
    else if (key=="status") status[cur]=val
    else if (key=="priority") priority[cur]=val
    else if (key=="depends_on") { has_deps[cur]=1; parse_dep_list(val) }
    else if (key=="blocked_reason") blocked_reason[cur]=val
    else if (key=="notes") notes[cur]=val
    else if (key=="created") created[cur]=val
    else if (key=="updated") updated[cur]=val
    else { unknown[cur, unknown_count[cur]] = raw; unknown_count[cur]++ }
    next
  }
  END {
    finish_task()
    print "tasks:"
    for (i=1; i<=norder; i++) {
      id=order[i]
      print "  - id: " id
      print "    title: " title[id]
      print "    status: " status[id]
      print "    priority: " priority[id]
      print_dep(id)
      print "    blocked_reason: " blocked_reason[id]
      print "    notes: " notes[id]
      print "    created: " created[id]
      print "    updated: " updated[id]
      for (k=0; k<unknown_count[id]; k++) print unknown[id,k]
    }
  }
  ' "$1"
}

awk_query() {
  # Generic query helper. mode passed as var.
  # modes: next, list, show, meta, unmet, dependents
  awk -v mode="$2" -v qid="$3" -v fstatus="$4" -v fready="$5" -v fblockeddeps="$6" '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function is_int(v) { return v ~ /^[0-9]+$/ }
  function unquote(s,    out,i,c,nxt) {
    if (s !~ /^".*"$/) return s
    sub(/^"/,"",s); sub(/"$/,"",s)
    out=""; i=1
    while (i <= length(s)) {
      c = substr(s,i,1)
      if (c == "\\") {
        nxt = substr(s,i+1,1)
        if (nxt == "n") { out = out "\n"; i+=2; continue }
        if (nxt == "t") { out = out "\t"; i+=2; continue }
        if (nxt == "r") { out = out "\r"; i+=2; continue }
        if (nxt == "\"") { out = out "\""; i+=2; continue }
        if (nxt == "\\") { out = out "\\"; i+=2; continue }
        out = out nxt; i+=2; continue
      }
      out = out c; i++
    }
    return out
  }
  function parse_dep_list(s,    inner, n, a, i, v) {
    dep_count[cur]=0; delete dep_list[cur]
    s=trim(s); if (s=="[]") { dep_count[cur]=0; return 1 }
    inner=s; sub(/^\[/,"",inner); sub(/\]$/,"",inner); inner=trim(inner)
    if (inner=="") { dep_count[cur]=0; return 1 }
    n=split(inner,a,","); dep_count[cur]=0
    for (i=1;i<=n;i++){ v=trim(a[i]); dep_list[cur,dep_count[cur]]=v+0; dep_count[cur]++ }
    return 1
  }
  function finish_task() {
    if (cur=="") return
    if (!(cur in seen)) { seen[cur]=1; order[++norder]=cur }
    if (!has_deps[cur]) dep_count[cur]=0
  }
  function prio_rank(p) { if (p=="high") return 3; if (p=="medium") return 2; if (p=="low") return 1; return 0 }
  function is_ready(id,    i,d) {
    if (status[id] != "pending") return 0
    for (i=0; i<dep_count[id]; i++) { d=dep_list[id,i]; if (status[d] != "done") return 0 }
    return 1
  }
  function unmet_list(id,    i,d,s,out) {
    out=""
    for (i=0; i<dep_count[id]; i++) { d=dep_list[id,i]; if (status[d] != "done") { if (out!="") out=out ","; out=out "#" d } }
    return out
  }
  BEGIN { cur=""; norder=0 }
  /^[ \t]*$/ { next }
  /^tasks:[ \t]*(\[\])?[ \t]*$/ { next }
  /^[ \t]*- id:[ \t]*/ { finish_task(); cur=$0; sub(/^[ \t]*- id:[ \t]*/, "", cur); cur=trim(cur)+0; has_deps[cur]=0; title[cur]=""; status[cur]="pending"; priority[cur]="medium"; blocked_reason[cur]=""; notes[cur]=""; created[cur]=""; updated[cur]=""; dep_count[cur]=0; next }
  cur != "" && /^[ \t]+[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/ {
    line=$0; sub(/^[ \t]+/, "", line); key=line; sub(/:.*/, "", key); val=line; sub(/^[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/, "", val); val=trim(val)
    if (key=="title") title[cur]=unquote(val)
    else if (key=="status") status[cur]=val
    else if (key=="priority") priority[cur]=val
    else if (key=="depends_on") { has_deps[cur]=1; parse_dep_list(val) }
    else if (key=="blocked_reason") blocked_reason[cur]=unquote(val)
    else if (key=="notes") notes[cur]=unquote(val)
    else if (key=="created") created[cur]=val
    else if (key=="updated") updated[cur]=val
    next
  }
  END {
    finish_task()
    if (mode=="next") {
      best=""; bestp=-1; bestid=999999999
      for (i=1; i<=norder; i++) {
        id=order[i]
        if (is_ready(id)) {
          p=prio_rank(priority[id])
          if (best=="" || p>bestp || (p==bestp && id+0 < bestid+0)) { best=id; bestp=p; bestid=id }
        }
      }
      if (best=="") print "No ready tasks."
      else print "#" best " [" priority[best] "] " title[best]
      exit 0
    }
    if (mode=="show") {
      found=0
      for (i=1; i<=norder; i++) {
        id=order[i]; if (id != qid+0) continue
        found=1
        print "id: " id
        print "title: " title[id]
        print "status: " status[id]
        print "priority: " priority[id]
        printf "depends_on: ["
        for (j=0; j<dep_count[id]; j++) { if (j>0) printf ", "; printf "%s", dep_list[id,j] }
        printf "]\n"
        ul=unmet_list(id)
        if (ul != "") print "waiting_on: " ul
        if (blocked_reason[id] != "") print "blocked_reason: " blocked_reason[id]
        if (notes[id] != "") print "notes: " notes[id]
        print "created: " created[id]
        print "updated: " updated[id]
      }
      if (!found) { print "todo.sh: task not found: " qid > "/dev/stderr"; exit 1 }
      exit 0
    }
    if (mode=="list") {
      for (i=1; i<=norder; i++) {
        id=order[i]
        if (fstatus != "" && status[id] != fstatus) continue
        ready=is_ready(id)
        ul=unmet_list(id)
        if (fready == "1" && !ready) continue
        if (fblockeddeps == "1" && ul == "") continue
        line="#" id " [" status[id] "/" priority[id] "] " title[id]
        if (dep_count[id] > 0) {
          line=line " deps=["
          for (j=0; j<dep_count[id]; j++) { if (j>0) line=line ","; line=line dep_list[id,j] }
          line=line "]"
        }
        if (ul != "") line=line " waiting on " ul
        if (status[id] == "blocked" && blocked_reason[id] != "") line=line " reason=\"" blocked_reason[id] "\""
        print line
      }
      exit 0
    }
    if (mode=="meta") {
      # prints key=value lines for a single id
      for (i=1; i<=norder; i++) {
        id=order[i]; if (id != qid+0) continue
        print "found=1"
        print "status=" status[id]
        print "priority=" priority[id]
        ul=unmet_list(id); print "waiting_on=" ul
        # dependents
        depn=""
        for (k=1; k<=norder; k++) {
          oid=order[k]
          for (j=0; j<dep_count[oid]; j++) { if (dep_list[oid,j] == id) { if (depn!="") depn=depn ","; depn=depn oid } }
        }
        print "dependents=" depn
        exit 0
      }
      print "found=0"
      exit 0
    }
    if (mode=="unmet") {
      for (i=1; i<=norder; i++) { id=order[i]; if (id == qid+0) { print unmet_list(id); exit 0 } }
      exit 1
    }
    if (mode=="dependents") {
      for (i=1; i<=norder; i++) {
        id=order[i]; if (id != qid+0) continue
        depn=""
        for (k=1; k<=norder; k++) {
          oid=order[k]
          for (j=0; j<dep_count[oid]; j++) { if (dep_list[oid,j] == id) { if (depn!="") depn=depn ","; depn=depn oid } }
        }
        print depn
        exit 0
      }
      exit 1
    }
  }
  ' "$1"
}

awk_mutate() {
  # mode: add|edit|remove|setstatus|block|unblock|start|done
  # args passed as vars
  awk -v mode="$2" -v now="$3" -v qid="$4" -v new_title="$5" -v new_status="$6" -v new_priority="$7" -v new_deps="$8" -v new_reason="$9" -v new_notes="${10}" -v force="${11}" '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function is_int(v) { return v ~ /^[0-9]+$/ }
  function is_date(v) { return v ~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/ }
  function unquote(s,    out,i,c,nxt) {
    if (s !~ /^".*"$/) return s
    sub(/^"/,"",s); sub(/"$/,"",s)
    out=""; i=1
    while (i <= length(s)) {
      c = substr(s,i,1)
      if (c == "\\") {
        nxt = substr(s,i+1,1)
        if (nxt == "n") { out = out "\n"; i+=2; continue }
        if (nxt == "t") { out = out "\t"; i+=2; continue }
        if (nxt == "r") { out = out "\r"; i+=2; continue }
        if (nxt == "\"") { out = out "\""; i+=2; continue }
        if (nxt == "\\") { out = out "\\"; i+=2; continue }
        # unknown escape: keep literally
        out = out nxt; i+=2; continue
      }
      out = out c; i++
    }
    return out
  }
  function q(s,    out,i,c) {
    out="\""
    for (i=1; i<=length(s); i++) {
      c = substr(s,i,1)
      if (c == "\\") out = out "\\\\"
      else if (c == "\"") out = out "\\\""
      else if (c == "\n") out = out "\\n"
      else if (c == "\t") out = out "\\t"
      else if (c == "\r") out = out "\\r"
      else out = out c
    }
    out = out "\""
    return out
  }
  function parse_dep_list(s,    inner, n, a, i, v) {
    dep_count[cur]=0; delete dep_list[cur]
    s=trim(s); if (s=="[]") { dep_count[cur]=0; return 1 }
    inner=s; sub(/^\[/,"",inner); sub(/\]$/,"",inner); inner=trim(inner)
    if (inner=="") { dep_count[cur]=0; return 1 }
    n=split(inner,a,","); dep_count[cur]=0
    for (i=1;i<=n;i++){ v=trim(a[i]); if(!is_int(v)) return 0; dep_list[cur,dep_count[cur]]=v+0; dep_count[cur]++ }
    return 1
  }
  function finish_task() {
    if (cur=="") return
    if (!(cur in seen)) { seen[cur]=1; order[++norder]=cur }
    if (!has_deps[cur]) dep_count[cur]=0
    if (cur+0 > maxid) maxid=cur+0
  }
  function print_dep(id,    i) {
    printf "    depends_on: ["
    for (i=0; i<dep_count[id]; i++) { if (i>0) printf ", "; printf "%s", dep_list[id,i] }
    printf "]\n"
  }
  function emit_task(id,    k) {
    print "  - id: " id
    print "    title: " q(title[id])
    print "    status: " status[id]
    print "    priority: " priority[id]
    print_dep(id)
    print "    blocked_reason: " q(blocked_reason[id])
    print "    notes: " q(notes[id])
    print "    created: " created[id]
    print "    updated: " updated[id]
    for (k=0; k<unknown_count[id]; k++) print unknown[id,k]
  }
  function unmet_list(id,    i,d,out) {
    out=""
    for (i=0; i<dep_count[id]; i++) { d=dep_list[id,i]; if (status[d] != "done") { if (out!="") out=out ","; out=out "#" d } }
    return out
  }
  function has_dep_ref(target,    i,j,oid) {
    for (i=1; i<=norder; i++) { oid=order[i]; if (oid==target) continue; for (j=0; j<dep_count[oid]; j++) if (dep_list[oid,j]==target) return oid }
    return ""
  }
  function validate_new_deps(id,    i,d,seenlocal,k,tmp,n,a,x,selfdep,errm) {
    # new_deps is comma-separated or "" meaning [] ; "__NONE__" also means []
    if (new_deps=="__NONE__") return ""
    n=split(new_deps,a,",")
    delete seenlocal
    for (i=1;i<=n;i++) {
      d=trim(a[i]); if (d=="") continue
      if (!is_int(d)) return "depends_on must be integer IDs"
      d=d+0
      if (d==id) return "self-dependency is not allowed"
      if (!(d in seen)) return "dependency id not found: " d
      if (d in seenlocal) return "duplicate dependency id: " d
      seenlocal[d]=1
    }
    return ""
  }
  function set_deps(id,    n,a,i,d,c) {
    dep_count[id]=0; delete dep_list[id]
    if (new_deps=="__NONE__" || new_deps=="") { dep_count[id]=0; return }
    n=split(new_deps,a,","); c=0
    for (i=1;i<=n;i++) { d=trim(a[i]); if (d=="") continue; dep_list[id,c]=d+0; c++ }
    dep_count[id]=c
  }
  BEGIN { cur=""; norder=0; maxid=0; found=0 }
  /^[ \t]*$/ { next }
  /^tasks:[ \t]*(\[\])?[ \t]*$/ { next }
  /^[ \t]*- id:[ \t]*/ {
    finish_task()
    cur=$0; sub(/^[ \t]*- id:[ \t]*/, "", cur); cur=trim(cur)+0
    has_deps[cur]=0; title[cur]=""; status[cur]="pending"; priority[cur]="medium"; blocked_reason[cur]=""; notes[cur]=""; created[cur]=now; updated[cur]=now; dep_count[cur]=0; unknown_count[cur]=0
    next
  }
  cur != "" && /^[ \t]+[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/ {
    line=$0; raw=line; sub(/^[ \t]+/, "", line)
    key=line; sub(/:.*/, "", key)
    val=line; sub(/^[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/, "", val); val=trim(val)
    if (key=="title") title[cur]=unquote(val)
    else if (key=="status") status[cur]=val
    else if (key=="priority") priority[cur]=val
    else if (key=="depends_on") { has_deps[cur]=1; if (!parse_dep_list(val)) { print "todo.sh: invalid depends_on for id " cur ": " val > "/dev/stderr"; exit 1 } }
    else if (key=="blocked_reason") blocked_reason[cur]=unquote(val)
    else if (key=="notes") notes[cur]=unquote(val)
    else if (key=="created") created[cur]=val
    else if (key=="updated") updated[cur]=val
    else { unknown[cur, unknown_count[cur]] = raw; unknown_count[cur]++ }
    next
  }
  END {
    finish_task()

    if (mode=="add") {
      nid=maxid+1
      # validate deps
      if (new_deps != "" && new_deps != "__NONE__") {
        # check deps exist
        n=split(new_deps,a,",")
        delete seenlocal
        for (i=1;i<=n;i++){ d=trim(a[i]); if(d=="") continue; if(!is_int(d)){ print "todo.sh: depends_on must be integer IDs" > "/dev/stderr"; exit 1 } d=d+0; if(!(d in seen)){ print "todo.sh: dependency id not found: " d > "/dev/stderr"; exit 1 } if(d in seenlocal){ print "todo.sh: duplicate dependency id: " d > "/dev/stderr"; exit 1 } seenlocal[d]=1 }
      }
      # status/priority already validated by shell
      seen[nid]=1; order[++norder]=nid
      title[nid]=new_title; status[nid]=new_status; priority[nid]=new_priority; blocked_reason[nid]=new_reason; notes[nid]=new_notes; created[nid]=now; updated[nid]=now; unknown_count[nid]=0
      dep_count[nid]=0
      if (new_deps != "" && new_deps != "__NONE__") {
        n=split(new_deps,a,","); c=0
        for (i=1;i<=n;i++){ d=trim(a[i]); if(d=="") continue; dep_list[nid,c]=d+0; c++ }
        dep_count[nid]=c
      }
      print "tasks:"
      for (i=1; i<=norder; i++) emit_task(order[i])
      print "__RESULT__ADDED__" nid "\t" title[nid] > "/dev/stderr"
      exit 0
    }

    # find target
    for (i=1; i<=norder; i++) if (order[i] == qid+0) found=1
    if (!found) { print "todo.sh: task not found: " qid > "/dev/stderr"; exit 1 }
    id=qid+0

    if (mode=="remove") {
      depref=has_dep_ref(id)
      if (depref != "" && force != "1") { print "todo.sh: cannot remove #" id " because task #" depref " depends on it (use --force)" > "/dev/stderr"; exit 1 }
      # if force, strip removed id from other tasks deps
      if (depref != "" && force == "1") {
        for (i=1; i<=norder; i++) {
          oid=order[i]; if (oid==id) continue
          c=0; changed=0
          for (j=0; j<dep_count[oid]; j++) {
            if (dep_list[oid,j] == id) { changed=1; continue }
            newdeps[oid,c]=dep_list[oid,j]; c++
          }
          if (changed) {
            dep_count[oid]=c
            for (j=0; j<c; j++) dep_list[oid,j]=newdeps[oid,j]
            updated[oid]=now
          }
        }
      }
      print "tasks:"
      for (i=1; i<=norder; i++) if (order[i] != id) emit_task(order[i])
      print "__RESULT__REMOVED__" id > "/dev/stderr"
      exit 0
    }

    if (mode=="start") {
      ul=unmet_list(id)
      if (ul != "" && force != "1") { print "todo.sh: cannot start #" id " because it is waiting on " ul " (use --force)" > "/dev/stderr"; exit 1 }
      status[id]="in_progress"; updated[id]=now
    } else if (mode=="done") {
      status[id]="done"; blocked_reason[id]=""; updated[id]=now
    } else if (mode=="block") {
      status[id]="blocked"; blocked_reason[id]=new_reason; updated[id]=now
    } else if (mode=="unblock") {
      status[id]="pending"; blocked_reason[id]=""; updated[id]=now
    } else if (mode=="edit") {
      if (new_title != "__KEEP__") title[id]=new_title
      if (new_status != "__KEEP__") {
        status[id]=new_status
        if (new_status == "done" && new_reason == "__KEEP__") blocked_reason[id]=""
        if (new_status == "pending" && new_reason == "__KEEP__") blocked_reason[id]=""
      }
      if (new_priority != "__KEEP__") priority[id]=new_priority
      if (new_reason != "__KEEP__") blocked_reason[id]=new_reason
      if (new_notes != "__KEEP__") notes[id]=new_notes
      if (new_deps != "__KEEP__") {
        # validate
        if (new_deps != "__NONE__" && new_deps != "") {
          n=split(new_deps,a,","); delete seenlocal
          for (j=1;j<=n;j++){ d=trim(a[j]); if(d=="") continue; if(!is_int(d)){ print "todo.sh: depends_on must be integer IDs" > "/dev/stderr"; exit 1 } d=d+0; if(d==id){ print "todo.sh: self-dependency is not allowed" > "/dev/stderr"; exit 1 } if(!(d in seen)){ print "todo.sh: dependency id not found: " d > "/dev/stderr"; exit 1 } if(d in seenlocal){ print "todo.sh: duplicate dependency id: " d > "/dev/stderr"; exit 1 } seenlocal[d]=1 }
        }
        set_deps(id)
      }
      updated[id]=now
    } else {
      print "todo.sh: unknown mutation mode: " mode > "/dev/stderr"; exit 1
    }

    print "tasks:"
    for (i=1; i<=norder; i++) emit_task(order[i])
    print "__RESULT__OK__" id "\t" status[id] "\t" title[id] > "/dev/stderr"
  }
  ' "$1"
}

awk_newly_unblocked() {
  # After marking qid done, list tasks that become ready now.
  awk -v qid="$2" '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function is_int(v) { return v ~ /^[0-9]+$/ }
  function unquote(s,    out,i,c,nxt) {
    if (s !~ /^".*"$/) return s
    sub(/^"/,"",s); sub(/"$/,"",s)
    out=""; i=1
    while (i <= length(s)) {
      c = substr(s,i,1)
      if (c == "\\") {
        nxt = substr(s,i+1,1)
        if (nxt == "n") { out = out "\n"; i+=2; continue }
        if (nxt == "t") { out = out "\t"; i+=2; continue }
        if (nxt == "r") { out = out "\r"; i+=2; continue }
        if (nxt == "\"") { out = out "\""; i+=2; continue }
        if (nxt == "\\") { out = out "\\"; i+=2; continue }
        out = out nxt; i+=2; continue
      }
      out = out c; i++
    }
    return out
  }
  function parse_dep_list(s,    inner, n, a, i, v) {
    dep_count[cur]=0; delete dep_list[cur]; s=trim(s); if (s=="[]") { dep_count[cur]=0; return 1 }
    inner=s; sub(/^\[/,"",inner); sub(/\]$/,"",inner); inner=trim(inner); if (inner=="") { dep_count[cur]=0; return 1 }
    n=split(inner,a,","); dep_count[cur]=0; for (i=1;i<=n;i++){ v=trim(a[i]); dep_list[cur,dep_count[cur]]=v+0; dep_count[cur]++ } return 1
  }
  function finish_task() { if (cur=="") return; if (!(cur in seen)) { seen[cur]=1; order[++norder]=cur } if (!has_deps[cur]) dep_count[cur]=0 }
  function is_ready(id,    i,d) { if (status[id] != "pending") return 0; for (i=0; i<dep_count[id]; i++) { d=dep_list[id,i]; if (status[d] != "done") return 0 } return 1 }
  BEGIN { cur=""; norder=0 }
  /^[ \t]*$/ { next }
  /^tasks:[ \t]*(\[\])?[ \t]*$/ { next }
  /^[ \t]*- id:[ \t]*/ { finish_task(); cur=$0; sub(/^[ \t]*- id:[ \t]*/, "", cur); cur=trim(cur)+0; has_deps[cur]=0; title[cur]=""; status[cur]="pending"; priority[cur]="medium"; dep_count[cur]=0; next }
  cur != "" && /^[ \t]+[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/ {
    line=$0; sub(/^[ \t]+/, "", line); key=line; sub(/:.*/, "", key); val=line; sub(/^[a-zA-Z_][a-zA-Z0-9_]*:[ \t]*/, "", val); val=trim(val)
    if (key=="title") title[cur]=unquote(val)
    else if (key=="status") status[cur]=val
    else if (key=="priority") priority[cur]=val
    else if (key=="depends_on") { has_deps[cur]=1; parse_dep_list(val) }
    next
  }
  END {
    finish_task()
    for (i=1; i<=norder; i++) {
      id=order[i]; if (!is_ready(id)) continue
      mentions=0
      for (j=0; j<dep_count[id]; j++) if (dep_list[id,j] == qid+0) mentions=1
      if (mentions) print "#" id " [" priority[id] "] " title[id]
    }
  }
  ' "$1"
}

cmd_init() {
  if [ -f "$TODO_FILE" ]; then
    err "file already exists: $TODO_FILE"
  fi
  dir=$(dirname "$TODO_FILE")
  [ -d "$dir" ] || mkdir -p "$dir" 2>/dev/null || err "cannot create directory: $dir"
  tmp=$(mktemp "$dir/.todo.XXXXXX") || err "failed to create temp file"
  printf 'tasks: []\n' > "$tmp" || { rm -f "$tmp"; err "failed to write $TODO_FILE"; }
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to create $TODO_FILE"; }
  printf 'Initialized %s\n' "$TODO_FILE"
}

cmd_validate() {
  require_file
  if awk_validate "$TODO_FILE"; then
    printf 'OK\n'
  else
    exit 1
  fi
}

cmd_add() {
  require_file
  title=""; priority="medium"; depends_on=""; notes=""; blocked_reason=""; status="pending"
  while [ $# -gt 0 ]; do
    case "$1" in
      --title) [ $# -ge 2 ] || err "--title requires a value"; title=$2; shift 2 ;;
      --title=*) title=${1#--title=}; shift ;;
      --priority) [ $# -ge 2 ] || err "--priority requires a value"; priority=$2; shift 2 ;;
      --priority=*) priority=${1#--priority=}; shift ;;
      --depends-on) [ $# -ge 2 ] || err "--depends-on requires a value"; depends_on=$2; shift 2 ;;
      --depends-on=*) depends_on=${1#--depends-on=}; shift ;;
      --notes) [ $# -ge 2 ] || err "--notes requires a value"; notes=$2; shift 2 ;;
      --notes=*) notes=${1#--notes=}; shift ;;
      --blocked-reason) [ $# -ge 2 ] || err "--blocked-reason requires a value"; blocked_reason=$2; shift 2 ;;
      --blocked-reason=*) blocked_reason=${1#--blocked-reason=}; shift ;;
      --status) [ $# -ge 2 ] || err "--status requires a value"; status=$2; shift 2 ;;
      --status=*) status=${1#--status=}; shift ;;
      -h|--help) usage ;;
      *) err "unknown argument: $1" ;;
    esac
  done
  [ -n "$title" ] || err "--title is required"
  is_priority "$priority" || err "invalid priority: $priority"
  is_status "$status" || err "invalid status: $status"
  deps_norm=$(normalize_depends "$depends_on") || err "depends_on must be comma-separated integer IDs"
  [ -n "$deps_norm" ] || deps_norm="__NONE__"
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "add" "$t" "0" "$title" "$status" "$priority" "$deps_norm" "$blocked_reason" "$notes" "0" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"
    cat "$errtmp" >&2
    rm -f "$errtmp"
    exit 1
  fi
  # extract result line
  result=$(grep '^__RESULT__ADDED__' "$errtmp" | tail -n 1 || true)
  # filter result markers from stderr output
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  if [ -n "$result" ]; then
    rid=$(printf '%s' "$result" | awk -F'__RESULT__ADDED__' '{print $2}' | awk -F'\t' '{print $1}' | tr -d ' ')
    rtitle=$(printf '%s' "$result" | awk -F'\t' '{print $2}')
    printf 'Added #%s: %s\n' "$rid" "$rtitle"
  else
    printf 'Added task.\n'
  fi
}

cmd_list() {
  require_file
  fstatus=""; fready="0"; fblockeddeps="0"
  while [ $# -gt 0 ]; do
    case "$1" in
      --status) [ $# -ge 2 ] || err "--status requires a value"; fstatus=$2; shift 2 ;;
      --status=*) fstatus=${1#--status=}; shift ;;
      --ready) fready="1"; shift ;;
      --blocked-deps) fblockeddeps="1"; shift ;;
      -h|--help) usage ;;
      *) err "unknown argument: $1" ;;
    esac
  done
  if [ -n "$fstatus" ]; then
    is_status "$fstatus" || err "invalid status: $fstatus"
  fi
  awk_query "$TODO_FILE" "list" "" "$fstatus" "$fready" "$fblockeddeps"
}

cmd_next() {
  require_file
  awk_query "$TODO_FILE" "next" "" "" "0" "0"
}

cmd_show() {
  require_file
  [ $# -ge 1 ] || err "show requires an ID"
  id=$1; shift
  is_int "$id" || err "invalid id: $id"
  awk_query "$TODO_FILE" "show" "$id" "" "0" "0"
}

cmd_start() {
  require_file
  force="0"; id=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --force) force="1"; shift ;;
      -*) err "unknown argument: $1" ;;
      *) if [ -z "$id" ]; then id=$1; else err "unexpected argument: $1"; fi; shift ;;
    esac
  done
  [ -n "$id" ] || err "start requires an ID"
  is_int "$id" || err "invalid id: $id"
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "start" "$t" "$id" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "$force" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"; cat "$errtmp" >&2; rm -f "$errtmp"; exit 1
  fi
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  result=$(grep '^__RESULT__OK__' "$errtmp" | tail -n 1 || true)
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  rtitle=$(printf '%s' "$result" | awk -F'\t' '{print $3}')
  printf 'Started #%s: %s\n' "$id" "$rtitle"
}

cmd_done() {
  require_file
  [ $# -ge 1 ] || err "done requires an ID"
  id=$1; shift
  is_int "$id" || err "invalid id: $id"
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "done" "$t" "$id" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "0" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"; cat "$errtmp" >&2; rm -f "$errtmp"; exit 1
  fi
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  result=$(grep '^__RESULT__OK__' "$errtmp" | tail -n 1 || true)
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  rtitle=$(printf '%s' "$result" | awk -F'\t' '{print $3}')
  printf 'Done #%s: %s\n' "$id" "$rtitle"
  # newly unblocked
  newly=$(awk_newly_unblocked "$TODO_FILE" "$id" || true)
  if [ -n "$newly" ]; then
    printf 'Newly ready:\n%s\n' "$newly"
  fi
}

cmd_block() {
  require_file
  id=""; reason=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --reason) [ $# -ge 2 ] || err "--reason requires a value"; reason=$2; shift 2 ;;
      --reason=*) reason=${1#--reason=}; shift ;;
      -*) err "unknown argument: $1" ;;
      *) if [ -z "$id" ]; then id=$1; else err "unexpected argument: $1"; fi; shift ;;
    esac
  done
  [ -n "$id" ] || err "block requires an ID"
  is_int "$id" || err "invalid id: $id"
  [ -n "$reason" ] || err "block requires --reason"
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "block" "$t" "$id" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "$reason" "__KEEP__" "0" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"; cat "$errtmp" >&2; rm -f "$errtmp"; exit 1
  fi
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  result=$(grep '^__RESULT__OK__' "$errtmp" | tail -n 1 || true)
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  rtitle=$(printf '%s' "$result" | awk -F'\t' '{print $3}')
  printf 'Blocked #%s: %s (reason: %s)\n' "$id" "$rtitle" "$reason"
}

cmd_unblock() {
  require_file
  [ $# -ge 1 ] || err "unblock requires an ID"
  id=$1; shift
  is_int "$id" || err "invalid id: $id"
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "unblock" "$t" "$id" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "0" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"; cat "$errtmp" >&2; rm -f "$errtmp"; exit 1
  fi
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  result=$(grep '^__RESULT__OK__' "$errtmp" | tail -n 1 || true)
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  rtitle=$(printf '%s' "$result" | awk -F'\t' '{print $3}')
  printf 'Unblocked #%s: %s\n' "$id" "$rtitle"
}

cmd_edit() {
  require_file
  id=""; title="__KEEP__"; status="__KEEP__"; priority="__KEEP__"; depends_on="__KEEP__"; notes="__KEEP__"; blocked_reason="__KEEP__"
  while [ $# -gt 0 ]; do
    case "$1" in
      --title) [ $# -ge 2 ] || err "--title requires a value"; title=$2; shift 2 ;;
      --title=*) title=${1#--title=}; shift ;;
      --status) [ $# -ge 2 ] || err "--status requires a value"; status=$2; shift 2 ;;
      --status=*) status=${1#--status=}; shift ;;
      --priority) [ $# -ge 2 ] || err "--priority requires a value"; priority=$2; shift 2 ;;
      --priority=*) priority=${1#--priority=}; shift ;;
      --depends-on) [ $# -ge 2 ] || err "--depends-on requires a value"; depends_on=$2; shift 2 ;;
      --depends-on=*) depends_on=${1#--depends-on=}; shift ;;
      --notes) [ $# -ge 2 ] || err "--notes requires a value"; notes=$2; shift 2 ;;
      --notes=*) notes=${1#--notes=}; shift ;;
      --blocked-reason) [ $# -ge 2 ] || err "--blocked-reason requires a value"; blocked_reason=$2; shift 2 ;;
      --blocked-reason=*) blocked_reason=${1#--blocked-reason=}; shift ;;
      -*) err "unknown argument: $1" ;;
      *) if [ -z "$id" ]; then id=$1; else err "unexpected argument: $1"; fi; shift ;;
    esac
  done
  [ -n "$id" ] || err "edit requires an ID"
  is_int "$id" || err "invalid id: $id"
  if [ "$status" != "__KEEP__" ]; then is_status "$status" || err "invalid status: $status"; fi
  if [ "$priority" != "__KEEP__" ]; then is_priority "$priority" || err "invalid priority: $priority"; fi
  if [ "$depends_on" != "__KEEP__" ]; then
    deps_norm=$(normalize_depends "$depends_on") || err "depends_on must be comma-separated integer IDs or none"
    if [ -z "$deps_norm" ]; then depends_on="__NONE__"; else depends_on="$deps_norm"; fi
  fi
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "edit" "$t" "$id" "$title" "$status" "$priority" "$depends_on" "$blocked_reason" "$notes" "0" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"; cat "$errtmp" >&2; rm -f "$errtmp"; exit 1
  fi
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  result=$(grep '^__RESULT__OK__' "$errtmp" | tail -n 1 || true)
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  rtitle=$(printf '%s' "$result" | awk -F'\t' '{print $3}')
  printf 'Updated #%s: %s\n' "$id" "$rtitle"
}

cmd_remove() {
  require_file
  force="0"; id=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --force) force="1"; shift ;;
      -*) err "unknown argument: $1" ;;
      *) if [ -z "$id" ]; then id=$1; else err "unexpected argument: $1"; fi; shift ;;
    esac
  done
  [ -n "$id" ] || err "remove requires an ID"
  is_int "$id" || err "invalid id: $id"
  t=$(today)
  # validate source first to avoid normalizing away malformed data
  if ! awk_validate "$TODO_FILE" >/dev/null 2>&1; then
    awk_validate "$TODO_FILE" || exit 1
  fi
  tmp=$(mktemp "$(dirname "$TODO_FILE")/.todo.XXXXXX") || err "failed to create temp file"
  errtmp=$(mktemp "$(dirname "$TODO_FILE")/.todoerr.XXXXXX") || { rm -f "$tmp"; err "failed to create temp file"; }
  if awk_mutate "$TODO_FILE" "remove" "$t" "$id" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "__KEEP__" "$force" > "$tmp" 2> "$errtmp"; then
    :
  else
    rm -f "$tmp"; cat "$errtmp" >&2; rm -f "$errtmp"; exit 1
  fi
  grep -v '^__RESULT__' "$errtmp" >&2 || true
  rm -f "$errtmp"
  if ! awk_validate "$tmp" >/dev/null 2>"${tmp}.valerr"; then
    rm -f "$tmp"
    cat "${tmp}.valerr" >&2 || true
    rm -f "${tmp}.valerr"
    err "resulting todo file would be invalid; no changes written"
  fi
  rm -f "${tmp}.valerr"
  mv "$tmp" "$TODO_FILE" || { rm -f "$tmp"; err "failed to update $TODO_FILE"; }
  printf 'Removed #%s\n' "$id"
}

case "$CMD" in
  init) cmd_init "$@" ;;
  add) cmd_add "$@" ;;
  list) cmd_list "$@" ;;
  next) cmd_next "$@" ;;
  show) cmd_show "$@" ;;
  start) cmd_start "$@" ;;
  done) cmd_done "$@" ;;
  block) cmd_block "$@" ;;
  unblock) cmd_unblock "$@" ;;
  edit) cmd_edit "$@" ;;
  remove) cmd_remove "$@" ;;
  validate) cmd_validate "$@" ;;
  -h|--help|help) usage ;;
  *) err "unknown command: $CMD" ;;
esac
