#!/usr/bin/env python3
"""Offline Codex -> Zeron v0.3.21 importer. No Frieren, no Rust compilation."""
import argparse, contextlib, datetime as dt, gc, hashlib, io, json, os, re, shutil, sqlite3, subprocess, sys, time, uuid
from collections import Counter, defaultdict
from pathlib import Path

NS=uuid.UUID("f454ae84-87c4-42d2-8b76-a398ac0fe72a")
def uid(s): return str(uuid.uuid5(NS,s))
def now(): return time.time_ns()//1_000_000
def js(v): return json.dumps(v,ensure_ascii=False,separators=(",",":"),allow_nan=False)
def norm(s): return re.sub(r"[^a-z0-9]","",str(s).lower())
def as_ms(x, fallback=0):
    try:
        if isinstance(x,(int,float)) and not isinstance(x,bool):
            return int(x*1000 if abs(x)<100_000_000_000 else x)
        return int(dt.datetime.fromisoformat(x.replace("Z","+00:00")).timestamp()*1000)
    except (ValueError,TypeError,AttributeError,OverflowError): return fallback
def txt(v):
    if isinstance(v,str): return v
    if isinstance(v,list): return "\n".join(filter(None,(txt(x) for x in v)))
    if isinstance(v,dict):
        for k in ("text","message","output_text","input_text","summary_text"):
            if k in v:
                t=txt(v[k])
                if t:return t
    return ""
def output(v): return v if isinstance(v,str) else js(v)
def first(d,*keys):
    for k in keys:
        v=d.get(k)
        if v is not None and v!="":return v
    return None
def conn_ro(path):
    return sqlite3.connect(path.resolve().as_uri()+"?mode=ro",uri=True)
def lines(path):
    if path.name.endswith(".zst"):
        try: import zstandard
        except ImportError: raise RuntimeError("Installer zstandard : python -m pip install zstandard")
        with path.open("rb") as f, zstandard.ZstdDecompressor().stream_reader(f) as reader, io.TextIOWrapper(reader,encoding="utf-8",errors="strict") as s:
            yield from s
    else:
        with path.open(encoding="utf-8",errors="strict") as f: yield from f
def read_records(path):
    for n,line in enumerate(lines(path),1):
        if not line.strip():continue
        try:
            v=json.loads(line)
            if not isinstance(v,dict):raise ValueError("not object")
        except (ValueError,UnicodeError) as exc:raise ValueError(f"{path}:{n}: JSON invalide") from exc
        yield n,v
def pathkey(path):
    if not path:return ""
    return os.path.normcase(os.path.normpath(str(path)))
def inside(cwd,root):
    try:return os.path.commonpath([pathkey(cwd),pathkey(root)])==pathkey(root)
    except ValueError:return False

def catalog(root):
    """Select newest usable SQLite catalog; do not copy auth, config or DB."""
    threads={}; projects=[]; warnings=[]
    candidates=sorted(root.glob("state_*.sqlite"),key=lambda p:int(p.stem.split("_")[-1]) if p.stem.split("_")[-1].isdigit() else -1,reverse=True)
    if (root/"state.sqlite").is_file():candidates.append(root/"state.sqlite")
    for p in candidates:
        try:
            with contextlib.closing(conn_ro(p)) as c:
                c.row_factory=sqlite3.Row
                tables={r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
                if "threads" not in tables: continue
                threads={str(r["id"]):dict(r) for r in c.execute("SELECT * FROM threads") if r["id"]}
                if {"projects","project_roots"}<=tables:
                    roots=defaultdict(list)
                    for r in c.execute("SELECT * FROM project_roots"):
                        d=dict(r)
                        if d.get("path"):roots[str(d.get("project_id"))].append(d)
                    for r in c.execute("SELECT * FROM projects"):
                        d=dict(r)
                        for rr in sorted(roots[str(d["id"])],key=lambda x:x.get("position") or 0):
                            projects.append({"id":str(d["id"]),"name":d.get("name"),"path":rr["path"],"created":as_ms(first(d,"created_at_ms","created_at")),"position":d.get("position"),"root_position":rr.get("position")})
                break
        except sqlite3.Error as e:warnings.append(f"Catalogue {p.name}: {e}")
    for p in (root/"session_index.jsonl",):
        if p.is_file():
            try:
                for _,d in read_records(p):
                    k=first(d,"id","thread_id","threadId")
                    name=first(d,"thread_name","name","title")
                    if k and name:threads.setdefault(str(k),{}).setdefault("index_title",name)
            except ValueError as e:warnings.append(str(e))
    # Codex desktop stores local workspace roots and display labels in global state.
    gp=root/".codex-global-state.json"
    if gp.is_file():
        try:
            d=json.loads(gp.read_text(encoding="utf-8"))
            labels=d.get("electron-saved-workspace-labels",{})
            roots=d.get("electron-saved-workspace-roots",[])
            if isinstance(roots,list):
                for i,r in enumerate(roots):
                    if isinstance(r,str) and not any(pathkey(x["path"])==pathkey(r) for x in projects):
                        projects.append({"id":"desktop:"+r,"name":labels.get(r) if isinstance(labels,dict) else None,"path":r,"created":0,"position":i})
        except (ValueError,OSError) as e:warnings.append(f"Global state: {e}")
    return threads,projects,warnings

def discover(root):
    for sub in ("sessions","archived_sessions"):
        d=root/sub
        if d.is_dir():
            for p in sorted(d.rglob("*")):
                if p.is_file() and not p.is_symlink() and p.resolve().is_relative_to(root.resolve()) and (p.name.endswith(".jsonl") or p.name.endswith(".jsonl.zst")):
                    yield p,sub=="archived_sessions"

def item_parts(item,typ,phase=None):
    k=norm(typ); role=item.get("role"); cid=first(item,"call_id","callId","id")
    if k in ("usermessage","agentmessage","message"):
        role=role or ("user" if k=="usermessage" else "assistant")
        if role not in ("user","assistant"):return []
        val=first(item,"message","text","content")
        t=txt(val)
        ret=[]
        if t:ret.append((role,"reasoning" if role=="assistant" and (phase or item.get("phase"))=="commentary" else "text",{"text":t}))
        if isinstance(val,list):
            for v in val:
                if isinstance(v,dict) and norm(v.get("type")) in ("inputimage","image","outputimage"):
                    # Original image bytes/URLs stay in the local raw source archive.
                    ret.append((role,"text",{"text":"[Image Codex : voir historique source conservé]"}))
        return ret
    if k in ("reasoning","agentreasoning","agentreasoningrawcontent","reasoningsummary"):
        t=txt(first(item,"summary","summary_text","text","content","message"))
        return [("assistant","reasoning",{"text":t})] if t else []
    if k in ("functioncalloutput","localshellcalloutput","mcptoolcalloutput","customtoolcalloutput","tooloutput","execcommandend"):
        if not cid:cid=first(item,"call_id","callId")
        v=first(item,"output","aggregated_output","aggregatedOutput","result","stdout")
        if v is None:v=""
        return [("assistant","result",{"cid":str(cid or ""),"output":output(v),"isError":bool(first(item,"isError","is_error")) or (item.get("exit_code") not in (None,0))})]
    if k in ("functioncall","customtoolcall","localshellcall","websearchcall","mcptoolcall","commandexecution","execcommandbegin","filechange","collabagenttoolcall","dynamictoolcall","imagegeneration","applypatch"):
        name=first(item,"name","tool","tool_name") or typ
        args=first(item,"arguments","input","action","command","changes")
        if k in ("commandexecution","execcommandbegin","localshellcall"):name="exec_command";args={"command":args}
        if isinstance(args,str):
            try:args=json.loads(args)
            except ValueError:pass
        result=first(item,"result","output","aggregated_output","aggregatedOutput")
        if isinstance(result,dict) and "content" in result:result=result["content"]
        err=bool(first(item,"isError","is_error")) or item.get("status")=="failed" or item.get("exit_code") not in (None,0)
        return [("assistant","tool",{"cid":str(cid or ""),"name":str(name),"server":item.get("server"),"input":args,"output":None if result is None else output(result),"isError":err,"resolved":result is not None or item.get("status") in ("completed","failed","declined")})]
    return []

def tool_shape(d):
    n=d["name"];a=d.get("input");k=norm(n);o=a if isinstance(a,dict) else {}
    if k in ("execcommand","shell","bash","exec","localshellcall","commandexecution"):
        v=o.get("command",a);return {"kind":"exec","command":v if isinstance(v,str) else output(v)}
    if k in ("readfile","read") and isinstance(o.get("path"),str):return {"kind":"readFile","path":o["path"]}
    if k=="writefile" and isinstance(o.get("path"),str):return {"kind":"writeFile","path":o["path"],**({"content":o["content"]} if isinstance(o.get("content"),str) else {})}
    if k in ("search","rg") and isinstance(first(o,"pattern","query"),str):return {"kind":"search","pattern":first(o,"pattern","query"),**({"path":o["path"]} if isinstance(o.get("path"),str) else {})}
    server=d.get("server")
    if server:return {"kind":"mcp","server":str(server),"tool":n,"input":a}
    return {"kind":"unknown","name":n,"input":a}

def parse(path,archived,threads):
    start_stat=path.stat()
    meta={}; events=[]; unknown=Counter(); sources=defaultdict(Counter); turn="0"; implicit=0
    created=0;last=0
    # Keep representations separate, then remove duplicate encodings per turn.
    for line,r in read_records(path):
        typ=r.get("type","");p=r.get("payload",{});p=p if isinstance(p,dict) else {}
        ts=as_ms(r.get("timestamp"),as_ms(p.get("timestamp")))
        if ts:created=created or ts;last=max(last,ts)
        if typ=="session_meta":
            meta.update(p["meta"] if isinstance(p.get("meta"),dict) else p);continue
        if typ=="turn_context":
            if p.get("turn_id"):turn=str(p["turn_id"])
            for k in ("cwd","model","effort"):
                if p.get(k) and not meta.get(k):meta[k]=p[k]
            continue
        ev=p.get("type","")
        if typ=="event_msg" and norm(ev) in ("taskstarted","turnstarted"):
            implicit+=1;turn=str(first(p,"turn_id","turnId") or f"turn-{implicit}");continue
        turn_id=str(first(p,"turn_id","turnId") or first(r,"turn_id","turnId") or turn)
        if typ=="event_msg" and norm(ev)=="itemcompleted":
            item=p.get("item",{});item=item if isinstance(item,dict) else {};kind=item.get("type","");origin="item"
        elif typ=="event_msg":
            item=p;kind=ev;origin="event"
        elif typ=="response_item":
            item=p;kind=p.get("type","");origin="response"
        elif typ=="message":
            item=r;kind=typ;origin="response"
        else:
            unknown[str(typ)]+=1;continue
        # Ignore internal injected context (not a user-authored message).
        if item.get("role") in ("system","developer"):continue
        parts=item_parts(item,kind)
        if not parts:
            unknown[f"{typ}:{kind}"]+=1;continue
        for role,kind2,data in parts:
            if role=="user" and kind2=="text" and data["text"].lstrip().lower().startswith(("<environment_context>","<user_instructions>","<system>","<developer>","# agents.md instructions","# context from my ide setup:")):continue
            # Explicit stable turn IDs are preferable; legacy events have no turn_id.
            events.append((line,ts,turn_id,origin,role,kind2,data))
    end_stat=path.stat()
    if (start_stat.st_size,start_stat.st_mtime_ns)!=(end_stat.st_size,end_stat.st_mtime_ns):raise RuntimeError(f"Historique modifié pendant la lecture : {path}. Fermer Codex.")
    m=re.search(r"([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})\.jsonl(?:\.zst)?$",path.name,re.I)
    tid=str(first(meta,"id","session_id") or (m.group(1) if m else uid(str(path))))
    db=threads.get(tid,{})
    # Legacy agent_message events sometimes omit phase, whereas response_item
    # and item_completed carry it. Prefer the explicit phase for identical
    # text in the same turn, rather than duplicating commentary as a final.
    phases=defaultdict(set)
    for _,_,turn,origin,role,k,d in events:
        if role=="assistant" and k in ("text","reasoning") and origin!="event":
            phases[(turn,d["text"])].add(k)
    events=[(line,ts,turn,origin,role,("reasoning" if role=="assistant" and k=="text" and origin=="event" and phases[(turn,d["text"])]=={"reasoning"} else k),d) for line,ts,turn,origin,role,k,d in events]
    # Duplicate representation of the same visible message within a turn.
    # Max multiplicity retained rather than globally deduplicating repeated text.
    for _,_,turn,origin,role,k,d in events:
        if k in ("text","reasoning"):
            key=(turn,role,k,d["text"])
            sources[key][origin]+=1
    chosen={k:max(v,key=lambda x:(v[x],{"item":3,"event":2,"response":1}[x])) for k,v in sources.items()}
    messages=[]; tools={}; part_no=0; current=None
    for line,ts,turn,origin,role,k,d in events:
        if k in ("text","reasoning") and chosen[(turn,role,k,d["text"])]!=origin:continue
        if k=="result" and d["cid"]:
            if d["cid"] in tools:
                q=tools[d["cid"]]
                if len(d["output"])>=len(q.get("output","")):q["output"]=d["output"]
                q["resolved"]=True;q["isError"]=d["isError"];continue
            # Keep orphaned output as a native tool part.
            d={**d,"name":"unmatched_codex_output","input":None,"resolved":True};k="tool"
        if k=="tool" and d["cid"] and d["cid"] in tools:
            q=tools[d["cid"]]
            if q.get("call",{}).get("name")=="unmatched_codex_output":q["call"]=tool_shape(d)
            if d.get("output") is not None:
                if len(d["output"])>=len(q.get("output","")):q["output"]=d["output"]
                q["resolved"]=True;q["isError"]=bool(d.get("isError"))
            continue
        section="reflection" if role=="assistant" and k in ("reasoning","tool","result") else "final"
        key=(role,turn,section)
        # Keep each user message separate; assistant reflection groups only contiguous events.
        if current is None or current[0]!=key or role=="user" or (section=="final" and k=="text"):
            entry={"id":uid(f"{tid}:message:{line}:{part_no}"),"role":role,"createdAt":ts or created or as_ms(path.stat().st_mtime),"status":"complete","parts":[]}
            messages.append(entry);current=(key,entry)
        part_no+=1
        part={"id":uid(f"{tid}:part:{line}:{part_no}"),"kind":k}
        if k=="text":part["text"]=d["text"]
        elif k=="reasoning":part["reasoning"]=d["text"]
        else:
            if k=="result":d={**d,"name":"unmatched_codex_output","input":None,"resolved":True}
            part.update(kind="tool",call=tool_shape(d),resolved=bool(d.get("resolved")))
            if d.get("resolved"):part["isError"]=bool(d.get("isError"))
            if d.get("output") is not None:part["output"]=d["output"]
            if d.get("cid"):tools[d["cid"]]=part
        current[1]["parts"].append(part)
    title=first(db,"name","index_title","title") or first(meta,"title","name")
    if not title:title=next((m["parts"][0].get("text","").splitlines()[0][:160] for m in messages if m["role"]=="user" and m["parts"][0].get("text")),"Codex "+tid[:8])
    source=meta.get("source")
    spawn=(source.get("subagent") or {}).get("thread_spawn",{}) if isinstance(source,dict) and isinstance(source.get("subagent"),dict) else {}
    parent=first(meta,"parent_thread_id","parentThreadId") or first(db,"parent_thread_id") or (first(spawn,"parent_thread_id","parentThreadId") if isinstance(spawn,dict) else None)
    return {"id":tid,"path":path,"title":str(title),"cwd":first(db,"cwd") or meta.get("cwd"),"parent":parent,"project":first(db,"project_id","projectId"),"archived":bool(db.get("archived",archived)),"created":as_ms(first(db,"created_at_ms","created_at"),created or as_ms(path.stat().st_mtime)),"last":as_ms(first(db,"updated_at_ms","updated_at"),last or created or as_ms(path.stat().st_mtime)),"branch":first(db,"git_branch","branch"),"messages":messages,"unknown":dict(unknown)}

def zroot():
    if os.getenv("ZERON_DATA_DIR"):return Path(os.environ["ZERON_DATA_DIR"])
    return Path(os.getenv("LOCALAPPDATA",str(Path.home()/"AppData/Local")))/"Zeron" if os.name=="nt" else Path.home()/".zeron"

@contextlib.contextmanager
def engine_lock(root):
    if os.name!="posix":raise RuntimeError("Écriture native limitée à macOS/Linux : verrou Windows non validé.")
    import fcntl
    with (root/"engine.lock").open("a+b") as f:
        try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:raise RuntimeError("Fermer Zeron ET son daemon avant --apply (engine.lock occupé).")
        try:yield
        finally:fcntl.flock(f,fcntl.LOCK_UN)

def load_registry(c):
    cols={x[1] for x in c.execute("PRAGMA table_info(snapshots)")}
    if not {"doc_id","bytes","saved_at","cursor","epoch","cursor_verified"}<=cols:raise RuntimeError("Schéma snapshots incompatible.")
    row=c.execute("SELECT bytes,saved_at FROM snapshots WHERE doc_id='registry1'").fetchone()
    if not row:raise RuntimeError("Ouvrir Zeron en profil local au moins une fois, puis le fermer.")
    s=json.loads(row[0]);base=row[1]
    if s.get("v")!=1:raise RuntimeError("Version de registre inconnue.")
    if c.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='row_deltas'").fetchone():
        for i,(seq,b) in enumerate(c.execute("SELECT seq,bytes FROM row_deltas WHERE doc_id='registry1' AND base_saved_at=? ORDER BY ordinal",(base,)),1):
            d=json.loads(b)
            if seq!=i or d.get("v")!=1:raise RuntimeError("Chaîne de registre incomplète. Ouvrir puis fermer Zeron pour réparation.")
            rows={(r["kind"],r["id"]):r for r in s["rows"]}
            rows.update({(r["kind"],r["id"]):r for r in d["rows"]})
            s.update({k:v for k,v in d.items() if k!="rows"});s["rows"]=list(rows.values())
    if s.get("pending") or s.get("serverSeq",0)!=0 or s.get("gcFloor",0)!=0:raise RuntimeError("Ce registre n'est pas un profil local pur. Aucun changement effectué.")
    s["localWrites"]=True
    return s

def add_row(s,kind,id,fields):
    clock=s["clock"];ms=max(now(),int(clock["last_ms"]));count=int(clock["counter"])+1 if ms==clock["last_ms"] else 0
    if count>999999:ms+=1;count=0
    clock.update(last_ms=ms,counter=count)
    hlc=f"{ms:013d}-{count:06d}-{s['deviceId']}"
    f={k:v for k,v in fields.items() if v is not None}
    s["rows"].append({"kind":kind,"id":id,"seq":0,"deleted":False,"fields":f,"clocks":{k:hlc for k in f}})

def snapshot(chatid,device,messages):
    try:from loro import LoroDoc,LoroMap,LoroList,LoroText,ExportMode
    except ImportError:raise RuntimeError("Installer loro==1.17.1 (requirements.txt).")
    doc=LoroDoc();meta=doc.get_map("meta");meta.insert("chatId",chatid);meta.insert("schemaVersion",1)
    lst=doc.get_list("messages")
    expected=[]
    for e in messages:
        m=lst.push_container(LoroMap())
        for k,v in e.items():
            if k!="parts":m.insert(k,v)
        m.insert("deviceId",device);parts=m.insert_container("parts",LoroList())
        for q in e["parts"]:
            part=parts.push_container(LoroMap())
            for k,v in q.items():
                if k in ("text","reasoning"):
                    t=part.insert_container(k,LoroText());t.insert(0,v)
                elif v is not None:part.insert(k,v)
        expected.append({**e,"deviceId":device})
    doc.commit();b=doc.export(ExportMode.Snapshot())
    # Fail before touching SQLite if serialization or structure differs.
    clone=LoroDoc();clone.import_(b)
    if clone.get_list("messages").get_deep_value()!=expected:raise RuntimeError("Round-trip Loro invalide : import annulé.")
    if clone.get_map("meta").get_deep_value()!={"chatId":chatid,"schemaVersion":1}:raise RuntimeError("Meta Loro invalide.")
    return bytes(b)

def plan(codex, keep_messages=False):
    threads,projects,warnings=catalog(codex)
    found={}
    for path,archived in discover(codex):
        obj=parse(path,archived,threads)
        obj["message_count"]=len(obj["messages"])
        obj["part_counts"]=dict(Counter(q["kind"] for m in obj["messages"] for q in m["parts"]))
        if obj["id"] in found:
            old=found[obj["id"]]
            warnings.append("Doublon de rollout "+obj["id"]+" : version la plus riche retenue; les deux sources sont archivées.")
            if (old["message_count"],old["last"])>=(obj["message_count"],obj["last"]):continue
        if not keep_messages:obj.pop("messages",None)
        found[obj["id"]]=obj
    for tid,d in threads.items():
        if tid not in found:
            warnings.append(f"Conversation {tid} : métadonnées présentes, historique introuvable.")
            found[tid]={"id":tid,"path":None,"title":str(first(d,"name","index_title","title") or "Codex "+tid[:8]),"cwd":d.get("cwd"),"parent":first(d,"parent_thread_id","parentThreadId"),"project":first(d,"project_id","projectId"),"archived":bool(d.get("archived",False)),"created":as_ms(first(d,"created_at_ms","created_at")) or now(),"last":as_ms(first(d,"updated_at_ms","updated_at")) or as_ms(first(d,"created_at_ms","created_at")) or now(),"branch":first(d,"git_branch","branch"),"messages":[],"unknown":{"missing_rollout":1}}
    return list(found.values()),projects,warnings,threads

def select_batch(chats,index,size):
    if size<1 or index<0:raise ValueError("batch size must be positive and index non-negative")
    start=index*size
    if start>=len(chats) and (chats or index):raise ValueError("batch index out of range")
    return chats[start:start+size]

def save_plan(path,codex,inventory,chats,projects,threads):
    os.umask(0o077)
    data={"version":1,"codex_home":str(codex.resolve()),
          "inventory":[[str(p.relative_to(codex)),*sig] for p,sig in inventory.items()],
          "chats":[{**{k:v for k,v in x.items() if k!="messages"},"path":str(x["path"].relative_to(codex)) if x.get("path") else None} for x in chats],
          "projects":projects,"threads":threads}
    temp=path.with_suffix(path.suffix+".tmp")
    temp.write_text(js(data),encoding="utf-8")
    os.replace(temp,path)

def load_plan(path,codex):
    data=json.loads(path.read_text(encoding="utf-8"))
    if data.get("version")!=1 or data.get("codex_home")!=str(codex.resolve()):raise RuntimeError("Plan incompatible avec ce CODEX_HOME.")
    chats=[]
    for x in data["chats"]:
        x=dict(x);rel=Path(x["path"]) if x.get("path") else None
        if rel and (rel.is_absolute() or ".." in rel.parts):raise RuntimeError("Chemin hors du snapshot dans le plan.")
        x["path"]=codex/rel if rel else None;chats.append(x)
    inventory={codex/rel:(int(size),int(mtime)) for rel,size,mtime in data["inventory"]}
    return chats,data["projects"],data["threads"],inventory

def prepare_backup(codex,root,chats,projects,inventory,threads):
    """Create the single full DB + immutable rollout backup before batch commits."""
    db=root/"profiles/local/docs.sqlite3"
    os.umask(0o077)
    with engine_lock(root),contextlib.closing(sqlite3.connect(db,timeout=5)) as c:
        c.execute("PRAGMA cache_size=-16384");c.execute("PRAGMA mmap_size=0")
        load_registry(c)
        current={path:(path.stat().st_size,path.stat().st_mtime_ns) for path,_ in discover(codex)}
        if inventory is not None and current!=inventory:raise RuntimeError("Historiques Codex modifiés depuis la simulation.")
        stamp=dt.datetime.now().strftime("%Y%m%d-%H%M%S")+"-"+uuid.uuid4().hex[:8]
        dest=root/"codex-import-backups"/stamp;dest.mkdir(parents=True,mode=0o700)
        with contextlib.closing(sqlite3.connect(dest/"docs.sqlite3")) as backup:c.backup(backup)
        raw=dest/"rollouts";raw.mkdir(mode=0o700)
        for path,sig in current.items():
            target=raw/path.relative_to(codex);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(path,target)
            st=path.stat()
            if (st.st_size,st.st_mtime_ns)!=sig:raise RuntimeError(f"Historique modifié pendant la sauvegarde : {path}")
        (dest/"catalog.json").write_text(js({"projects":projects,"chats":[{k:str(v) if isinstance(v,Path) else v for k,v in x.items() if k!="messages"} for x in chats]}),encoding="utf-8")
    return dest

def apply(codex,root,chats,projects,inventory=None,threads=None,all_chats=None,backup_dir=None):
    db=root/"profiles/local/docs.sqlite3"
    if not db.is_file():raise RuntimeError(f"Base Zeron locale inexistante : {db}")
    # Restrict backup and raw archive to user's local account.
    os.umask(0o077)
    with engine_lock(root),contextlib.closing(sqlite3.connect(db,timeout=5)) as c:
        # Keep SQLite's page cache bounded during the large atomic import.
        # Dirty pages are spilled to the WAL; the transaction remains atomic.
        c.execute("PRAGMA cache_size=-16384")
        c.execute("PRAGMA mmap_size=0")
        s=load_registry(c);device=s["deviceId"]
        rows={(r["kind"],r["id"]):r for r in s["rows"]}
        existing={pathkey(r["fields"].get("path")):r["id"] for r in s["rows"] if r["kind"]=="spaces" and not r.get("deleted") and r["fields"].get("deviceId")==device}
        all_chats=all_chats or chats
        ids={x["id"]:uid("chat:"+x["id"]) for x in all_chats}
        folders=list(projects)
        for x in all_chats:
            cwd=x["cwd"]
            if cwd and Path(cwd).resolve()!=Path.home().resolve() and not any(inside(cwd,f["path"]) for f in folders):
                folders.append({"id":"cwd:"+cwd,"path":cwd,"name":Path(cwd).name or cwd,"created":x["created"]})
        # Back up before any modification; archive all raw rollouts (including duplicates).
        current={path:(path.stat().st_size,path.stat().st_mtime_ns) for path,_ in discover(codex)}
        if inventory is not None and current!=inventory:raise RuntimeError("Historiques Codex modifiés depuis la simulation. Fermer Codex et réessayer.")
        dest=backup_dir
        if dest is None:
            stamp=dt.datetime.now().strftime("%Y%m%d-%H%M%S")+"-"+uuid.uuid4().hex[:8]
            dest=root/"codex-import-backups"/stamp;dest.mkdir(parents=True,mode=0o700)
            with contextlib.closing(sqlite3.connect(dest/"docs.sqlite3")) as backup:c.backup(backup)
            raw=dest/"rollouts";raw.mkdir(mode=0o700)
            for path,sig in current.items():
                target=raw/path.relative_to(codex);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(path,target)
                st=path.stat()
                if (st.st_size,st.st_mtime_ns)!=sig:raise RuntimeError(f"Historique modifié pendant la sauvegarde : {path}")
            (dest/"catalog.json").write_text(js({"projects":projects,"chats":[{k:str(v) if isinstance(v,Path) else v for k,v in x.items() if k!="messages"} for x in all_chats]}),encoding="utf-8")
        elif not (dest/"docs.sqlite3").is_file() or not (dest/"rollouts").is_dir():
            raise RuntimeError("Sauvegarde batch introuvable ou incomplète.")
        new=0;skips=0;spaces=0
        # Transaction atomic: chat snapshots and registry are committed together.
        c.execute("BEGIN IMMEDIATE")
        try:
            for f in folders:
                path=str(f["path"]);key=pathkey(path)
                if key in existing:continue
                sid=uid("space:"+str(f["id"])+":"+key)
                if ("spaces",sid) in rows:continue
                add_row(s,"spaces",sid,{"id":sid,"deviceId":device,"path":path,"name":f.get("name") or Path(path).name,"gitDetected":(Path(path)/".git").exists(),"createdAt":f.get("created") or now()})
                existing[key]=sid;spaces+=1
            for x in chats:
                cid=ids[x["id"]]
                if ("chats",cid) in rows or c.execute("SELECT 1 FROM snapshots WHERE doc_id=?",(cid,)).fetchone():skips+=1;continue
                cwd=x["cwd"]
                choices=[f for f in folders if cwd and inside(cwd,f["path"])]
                preferred=[f for f in choices if str(f["id"])==str(x["project"])]
                if not cwd and x["project"] is not None:preferred=[f for f in folders if str(f["id"])==str(x["project"])]
                match=max(preferred or choices,key=lambda f:len(pathkey(f["path"])),default=None)
                sid=existing.get(pathkey(match["path"])) if match else None
                parent=ids.get(str(x["parent"])) if x["parent"] and str(x["parent"])!=x["id"] else None
                parsed=parse(x["path"],x.get("archived",False),threads or {}) if x.get("path") else None
                messages=parsed["messages"] if parsed else []
                preview=next((q["text"] for m in reversed(messages) for q in reversed(m["parts"]) if q["kind"]=="text"),"")
                fields={"id":cid,"deviceId":device,"title":x["title"],"archived":x["archived"],"cwd":cwd,"branch":x["branch"],"createdAt":x["created"],"lastMessageAt":x["last"],"lastSeenAt":now(),"lastMessagePreview":preview[:300],"spaceId":sid,"roomGen":2,"parentChatId":parent,"childKind":"subagent" if parent else None}
                b=snapshot(cid,device,messages)
                c.execute("INSERT INTO snapshots(doc_id,bytes,saved_at,cursor,epoch,cursor_verified) VALUES(?,?,?,?,?,0)",(cid,b,now(),0,2))
                add_row(s,"chats",cid,fields);new+=1
                del messages,parsed,b
                if new%20==0:
                    print(f"{new} chats préparés",flush=True)
                    gc.collect()
                    try:__import__("ctypes").CDLL(None).malloc_trim(0)
                    except (AttributeError,OSError):pass
            if new or spaces:
                c.execute("UPDATE snapshots SET bytes=?,saved_at=? WHERE doc_id='registry1'",(js(s).encode(),now()))
                if c.execute("SELECT 1 FROM sqlite_master WHERE name='row_deltas'").fetchone():c.execute("DELETE FROM row_deltas WHERE doc_id='registry1'")
            if c.execute("PRAGMA quick_check").fetchone()[0]!="ok":raise RuntimeError("SQLite quick_check a échoué.")
            c.commit()
        except BaseException:c.rollback();raise
        return {"imported":new,"skipped":skips,"spaces":spaces,"backup":str(dest)}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--codex-home",type=Path,default=Path(os.environ.get("CODEX_HOME",Path.home()/".codex")))
    parser.add_argument("--zeron-home",type=Path,default=zroot())
    parser.add_argument("--apply",action="store_true",help="Écrire dans le profil LOCAL, après fermeture de Zeron; sinon simulation.")
    parser.add_argument("--save-plan",type=Path,help="Écrire un plan privé, réutilisable pour les lots.")
    parser.add_argument("--plan-file",type=Path,help="Lire un plan déjà préparé.")
    parser.add_argument("--batch-size",type=int,default=100)
    parser.add_argument("--batch-index",type=int)
    parser.add_argument("--run-batches",action="store_true",help="Lancer chaque lot dans un nouveau processus séquentiel.")
    parser.add_argument("--backup-dir",type=Path,help=argparse.SUPPRESS)
    args=parser.parse_args()
    if not args.codex_home.is_dir():parser.error("CODEX_HOME inexistant")
    if args.batch_size<1:parser.error("--batch-size doit être supérieur à zéro")
    if args.save_plan and args.plan_file:parser.error("Utiliser --save-plan ou --plan-file, pas les deux.")
    if args.save_plan and args.apply:parser.error("Préparer le plan sans --apply.")
    if args.run_batches and (not args.apply or not args.plan_file or args.batch_index is not None):parser.error("--run-batches nécessite --apply et --plan-file, sans --batch-index.")
    if args.plan_file:
        chats,projects,threads,inventory=load_plan(args.plan_file,args.codex_home)
        warnings=[]
    else:
        inventory={path:(path.stat().st_size,path.stat().st_mtime_ns) for path,_ in discover(args.codex_home)}
        chats,projects,warnings,threads=plan(args.codex_home)
        if inventory!={path:(path.stat().st_size,path.stat().st_mtime_ns) for path,_ in discover(args.codex_home)}:raise RuntimeError("Historiques modifiés pendant la lecture. Fermer Codex puis réessayer.")
        if args.save_plan:
            save_plan(args.save_plan,args.codex_home,inventory,chats,projects,threads)
            print(f"Plan privé enregistré : {args.save_plan}")
    total=Counter()
    for x in chats:total.update(x.get("part_counts",{}))
    print(json.dumps({"chats":len(chats),"projects":len(projects),"archived":sum(x["archived"] for x in chats),"subagents":sum(bool(x["parent"]) for x in chats),"parts":dict(total),"missing_rollouts":sum(x.get("unknown",{}).get("missing_rollout",0) for x in chats)},ensure_ascii=False))
    if args.run_batches:
        count=max(1,(len(chats)+args.batch_size-1)//args.batch_size)
        backup=prepare_backup(args.codex_home,args.zeron_home,chats,projects,inventory,threads)
        print(f"Sauvegarde complète prête : {backup}",flush=True)
        for i in range(count):
            cmd=[sys.executable,"-u",str(Path(__file__).resolve()),"--codex-home",str(args.codex_home),"--zeron-home",str(args.zeron_home),"--plan-file",str(args.plan_file),"--batch-size",str(args.batch_size),"--batch-index",str(i),"--backup-dir",str(backup),"--apply"]
            print(f"Démarrage lot {i+1}/{count} ({min(i*args.batch_size,len(chats)) + 1}–{min((i+1)*args.batch_size,len(chats))})",flush=True)
            subprocess.run(cmd,check=True)
        return
    if args.batch_index is not None:
        if not args.plan_file:parser.error("--batch-index nécessite --plan-file")
        try:batch=select_batch(chats,args.batch_index,args.batch_size)
        except ValueError as e:parser.error(str(e))
        print(f"Lot {args.batch_index+1} : {len(batch)} conversations",flush=True)
    else:batch=chats
    if args.apply:
        if not chats and not projects:raise RuntimeError("Rien à importer.")
        try:
            import loro
        except ImportError:raise RuntimeError("Installer les dépendances : python -m pip install -r requirements.txt")
        print(json.dumps(apply(args.codex_home,args.zeron_home,batch,projects,inventory,threads,all_chats=chats,backup_dir=args.backup_dir),ensure_ascii=False,indent=2))
    else:print("Simulation uniquement : aucune écriture. Ajouter --apply pour importer.")
if __name__=="__main__":
    try:main()
    except Exception as e:print(f"ERREUR: {e}",file=sys.stderr);sys.exit(1)
