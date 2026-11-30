import importlib.util, json, sqlite3, tempfile, unittest, os
from pathlib import Path
from unittest.mock import patch
import codex_to_zeron as m

class TestImport(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.root=Path(self.temp.name)
        self.codex=self.root/"codex"
        self.session=self.codex/"sessions/2026/11/27"
        self.session.mkdir(parents=True)
        self.zeron=self.root/"zeron"
        self.profile=self.zeron/"profiles/local"
        self.profile.mkdir(parents=True)
        self.db=self.profile/"docs.sqlite3"
        self.tid="11111111-2222-3333-4444-555555555555"
        self.cwd=str(self.root/"project/sub")
        self.proj=str(self.root/"project")
        with sqlite3.connect(self.codex/"state_5.sqlite") as c:
            c.executescript("CREATE TABLE threads(id TEXT PRIMARY KEY,name TEXT,title TEXT,cwd TEXT,archived INTEGER,created_at_ms INTEGER,updated_at_ms INTEGER); CREATE TABLE projects(id TEXT PRIMARY KEY,name TEXT,created_at_ms INTEGER,position INTEGER); CREATE TABLE project_roots(project_id TEXT,path TEXT,position INTEGER);")
            c.execute("INSERT INTO threads VALUES(?,?,?,?,?,?,?)",(self.tid,"Renamed chat","Initial",self.cwd,0,1795770000000,1795770002000))
            c.execute("INSERT INTO projects VALUES(?,?,?,?)",("p","My folder",1795770000000,1))
            c.execute("INSERT INTO project_roots VALUES(?,?,?)",("p",self.proj,1))
        self.raw=self.session/f"rollout-{self.tid}.jsonl"
        def item(x):return {"type":"event_msg","payload":{"type":"item_completed","turn_id":"t","item":x}}
        self.events=[
            {"type":"session_meta","payload":{"id":self.tid,"cwd":self.cwd}},
            {"type":"event_msg","payload":{"type":"task_started","turn_id":"t"}},
            {"type":"event_msg","payload":{"type":"user_message","message":"Bonjour","turn_id":"t"}},
            item({"type":"UserMessage","id":"u","content":[{"type":"Text","text":"Bonjour"}]}),
            {"type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"private system"}]}},
            item({"type":"AgentMessage","id":"c","phase":"commentary","text":"Checking"}),
            item({"type":"Reasoning","id":"r","summary":[{"text":"Reasoning"}]}),
            item({"type":"FunctionCall","id":"tool","call_id":"c1","name":"exec_command","arguments":{"command":"pwd"}}),
            item({"type":"FunctionCallOutput","id":"out","call_id":"c1","output":"very long\nresult"}),
            item({"type":"AgentMessage","id":"a","phase":"final","text":"Réponse"}),
            {"type":"unrecognized","payload":{"example":1}},
        ]
        self.raw.write_text("\n".join(map(json.dumps,self.events))+"\n")
        (self.codex/"auth.json").write_text("never copy")
        self.state={"v":1,"resyncEpoch":1,"deviceId":"device","serverSeq":0,"gcFloor":0,"clock":{"last_ms":0,"counter":0},"localWrites":True,"rows":[],"pending":[]}
        with sqlite3.connect(self.db) as c:
            c.executescript("CREATE TABLE snapshots(doc_id TEXT PRIMARY KEY,bytes BLOB NOT NULL,saved_at INTEGER NOT NULL,cursor INTEGER,epoch INTEGER,cursor_verified INTEGER NOT NULL DEFAULT 0); CREATE TABLE row_deltas(ordinal INTEGER PRIMARY KEY,doc_id TEXT,bytes BLOB,base_saved_at INTEGER,seq INTEGER);")
            c.execute("INSERT INTO snapshots(doc_id,bytes,saved_at) VALUES(?,?,?)",("registry1",json.dumps(self.state).encode(),1))
    def tearDown(self):self.temp.cleanup()
    def test_parser(self):
        chats,projs,w,_=m.plan(self.codex,keep_messages=True)
        self.assertEqual(len(chats),1)
        chat=chats[0]
        self.assertEqual(chat["title"],"Renamed chat")
        self.assertEqual(projs[0]["name"],"My folder")
        self.assertEqual([x["role"] for x in chat["messages"]],["user","assistant","assistant"])
        parts=[x for e in chat["messages"] for x in e["parts"]]
        self.assertEqual([x["kind"] for x in parts],["text","reasoning","reasoning","tool","text"])
        self.assertEqual(parts[3]["output"],"very long\nresult")
        self.assertEqual(parts[3]["call"],{"kind":"exec","command":"pwd"})
        self.assertEqual(len({x["id"] for x in parts}),5)
        self.assertEqual(chat["unknown"]["unrecognized"],1)
    def test_plan_releases_transcripts(self):
        chats,_,_,_=m.plan(self.codex)
        self.assertNotIn("messages",chats[0])
        self.assertEqual(chats[0]["message_count"],3)
        self.assertEqual(chats[0]["part_counts"],{"text":2,"reasoning":2,"tool":1})
    def test_plan_file_round_trip(self):
        inventory={p:(p.stat().st_size,p.stat().st_mtime_ns) for p,_ in m.discover(self.codex)}
        chats,projects,_,threads=m.plan(self.codex)
        path=self.root/"private-plan.json"
        m.save_plan(path,self.codex,inventory,chats,projects,threads)
        loaded=m.load_plan(path,self.codex)
        self.assertEqual(loaded[0][0]["path"],self.raw)
        self.assertEqual(loaded[0][0]["title"],chats[0]["title"])
        self.assertEqual(loaded[3],inventory)
    def test_batch_bounds(self):
        chats=[{"id":str(i)} for i in range(5)]
        self.assertEqual(m.select_batch(chats,0,2),chats[:2])
        self.assertEqual(m.select_batch(chats,2,2),chats[4:])
        with self.assertRaises(ValueError):m.select_batch(chats,3,2)
    def test_registry_delta(self):
        r={"kind":"spaces","id":"old","fields":{"id":"old","path":"/old","deviceId":"device"},"clocks":{}}
        d={k:v for k,v in self.state.items() if k!="deviceId"};d["rows"]=[r]
        with sqlite3.connect(self.db) as c:
            c.execute("INSERT INTO row_deltas(doc_id,bytes,base_saved_at,seq) VALUES(?,?,?,?)",("registry1",json.dumps(d).encode(),1,1))
            self.assertEqual(m.load_registry(c)["rows"],[r])
    def test_transaction_and_idempotence_mock_snapshot(self):
        chats,projs,w,_=m.plan(self.codex)
        with patch.object(m,"snapshot",return_value=b"synthetic-not-loro"):
            r=m.apply(self.codex,self.zeron,chats,projs)
            self.assertEqual(r["imported"],1)
            self.assertEqual(r["spaces"],1)
            r2=m.apply(self.codex,self.zeron,chats,projs)
            self.assertEqual(r2["skipped"],1)
        with sqlite3.connect(self.db) as c:
            self.assertEqual(c.execute("SELECT COUNT(*) FROM snapshots").fetchone()[0],2)
            s=json.loads(c.execute("SELECT bytes FROM snapshots WHERE doc_id='registry1'").fetchone()[0])
            self.assertEqual(len(s["rows"]),2)
            self.assertEqual(s["rows"][1]["fields"]["spaceId"],s["rows"][0]["id"])
            self.assertIn("lastSeenAt",s["rows"][1]["fields"])
            self.assertEqual(c.execute("SELECT epoch FROM snapshots WHERE doc_id!='registry1'").fetchone()[0],2)
        b=Path(r["backup"])
        self.assertTrue((b/"rollouts"/self.raw.relative_to(self.codex)).exists())
        self.assertFalse(any(b.rglob("auth.json")))
    def test_home_directory_is_not_a_space(self):
        chat={"id":"home-chat","path":None,"title":"Home chat","cwd":str(Path.home()),"parent":None,"project":None,"archived":False,"created":1,"last":2,"branch":None}
        with patch.object(m,"snapshot",return_value=b"synthetic-not-loro"):
            result=m.apply(self.codex,self.zeron,[chat],[],all_chats=[chat])
        self.assertEqual(result["spaces"],0)
        with sqlite3.connect(self.db) as c:
            s=json.loads(c.execute("SELECT bytes FROM snapshots WHERE doc_id='registry1'").fetchone()[0])
        row=next(r for r in s["rows"] if r["kind"]=="chats")
        self.assertNotIn("spaceId",row["fields"])
        self.assertGreater(row["fields"]["lastSeenAt"],0)
    def test_batch_keeps_parent_reference(self):
        parent={"id":"parent","path":None,"title":"Parent","cwd":None,"parent":None,"project":None,"archived":False,"created":1,"last":2,"branch":None,"part_counts":{}}
        child={"id":"child","path":None,"title":"Child","cwd":None,"parent":"parent","project":None,"archived":False,"created":1,"last":2,"branch":None,"part_counts":{}}
        with patch.object(m,"snapshot",return_value=b"synthetic-not-loro"):
            m.apply(self.codex,self.zeron,[child],[],all_chats=[parent,child])
        with sqlite3.connect(self.db) as c:
            s=json.loads(c.execute("SELECT bytes FROM snapshots WHERE doc_id='registry1'").fetchone()[0])
        row=next(r for r in s["rows"] if r["kind"]=="chats")
        self.assertEqual(row["fields"]["parentChatId"],m.uid("chat:parent"))
    def test_rollback(self):
        chats,projs,w,_=m.plan(self.codex)
        with patch.object(m,"snapshot",side_effect=RuntimeError("boom")):
            with self.assertRaises(RuntimeError):m.apply(self.codex,self.zeron,chats,projs)
        with sqlite3.connect(self.db) as c:
            self.assertEqual(c.execute("SELECT COUNT(*) FROM snapshots").fetchone()[0],1)
            self.assertEqual(m.load_registry(c)["rows"],[])
    @unittest.skipUnless(importlib.util.find_spec("loro"),"official loro wheel unavailable")
    def test_real_loro(self):
        chats,projs,w,_=m.plan(self.codex,keep_messages=True)
        b=m.snapshot("chat","device",chats[0]["messages"])
        self.assertGreater(len(b),0)
        r=m.apply(self.codex,self.zeron,chats,projs)
        self.assertEqual(r["imported"],1)
    def test_lock(self):
        with m.engine_lock(self.zeron):
            with self.assertRaises(RuntimeError):
                with m.engine_lock(self.zeron):pass
if __name__=="__main__":unittest.main()
