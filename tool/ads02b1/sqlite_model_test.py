"""Independent host SQLite transaction model, NOT Android adapter execution."""
import sqlite3, tempfile, pathlib, threading, unittest

class SQLiteModel(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.path=pathlib.Path(self.tmp.name)/'ledger.db'
        with self.connect() as c:
            c.execute('CREATE TABLE ledger(id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL, epoch TEXT NOT NULL, charged INTEGER NOT NULL CHECK(charged BETWEEN 0 AND 4), watermark INTEGER NOT NULL CHECK(watermark=revision))')
            c.execute("INSERT INTO ledger VALUES(1,7,'test',3,7)")
    def tearDown(self): self.tmp.cleanup()
    def connect(self):
        c=sqlite3.connect(self.path,timeout=1,isolation_level=None); c.execute('PRAGMA journal_mode=DELETE'); c.execute('PRAGMA synchronous=FULL'); return c
    def cas(self, revision, charge, *, fail=False):
        with self.connect() as c:
            c.execute('BEGIN IMMEDIATE')
            try:
                n=c.execute("UPDATE ledger SET revision=?,charged=?,watermark=? WHERE id=1 AND epoch='test' AND revision=?",(revision+1,charge,revision+1,revision)).rowcount
                if fail: raise OSError('injected before commit')
                c.execute('COMMIT'); return n==1
            except BaseException:
                c.execute('ROLLBACK'); raise
    def row(self):
        with self.connect() as c: return c.execute('SELECT revision,charged,watermark FROM ledger').fetchone()
    def test_two_connections_last_slot(self):
        gate=threading.Barrier(2); out=[]; errors=[]
        def run():
            try: gate.wait(); out.append(self.cas(7,4))
            except BaseException as e: errors.append(e)
        ts=[threading.Thread(target=run) for _ in range(2)]
        for t in ts:t.start()
        for t in ts:t.join()
        self.assertEqual(errors,[]); self.assertEqual(sorted(out),[False,True]); self.assertEqual(self.row(),(8,4,8))
    def test_precommit_fault(self):
        with self.assertRaises(OSError):self.cas(7,4,fail=True)
        self.assertEqual(self.row(),(7,3,7))
    def test_lost_ack_no_second_charge(self):
        self.assertTrue(self.cas(7,4)); self.assertFalse(self.cas(7,4)); self.assertEqual(self.row(),(8,4,8))
    def test_constraint_rollback(self):
        with self.assertRaises(sqlite3.IntegrityError):self.cas(7,5)
        self.assertEqual(self.row(),(7,3,7))
    def test_readonly(self):
        with sqlite3.connect(self.path.as_uri()+'?mode=ro',uri=True) as c:
            with self.assertRaises(sqlite3.OperationalError):c.execute('UPDATE ledger SET charged=4')
        self.assertEqual(self.row(),(7,3,7))
if __name__=='__main__': unittest.main(verbosity=2)
