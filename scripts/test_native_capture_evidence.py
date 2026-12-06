"""D008d isolated rejection tests; live raster controls run in native smoke."""
import json
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch
import native_capture_evidence as v

def chunk(kind,data):
    return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data))

def png(w=2,h=2):
    raw=(b'\x00'+b'\x01\x02\x03\xff'*w)*h
    return (v.SIG+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,6,0,0,0))+
            chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b''))

class EvidenceTests(unittest.TestCase):
    def test_valid_png(self):
        self.assertEqual(v.decode_png(png(),(2,2)),[b'\x01\x02\x03'*2]*2)

    def test_bad_signature(self):
        with self.assertRaises(ValueError): v.decode_png(b'bad'+png(),(2,2))

    def test_crc(self):
        data=bytearray(png()); data[40]^=1
        with self.assertRaises(ValueError): v.decode_png(data,(2,2))

    def test_truncated(self):
        with self.assertRaises(ValueError): v.decode_png(png()[:-5],(2,2))

    def test_wrong_viewport(self):
        with self.assertRaises(ValueError): v.decode_png(png(),(3,2))

    def test_trailing(self):
        with self.assertRaises(ValueError): v.decode_png(png()+b'bad',(2,2))

    def clock(self,mutate=None):
        records=[{'attempt':a,'event':e,'ns':i+1} for i,(a,e) in
                 enumerate([(0,e) for e in v.EARLY]+[(1,e) for e in v.BRACKET])]
        if mutate: mutate(records)
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'timing.jsonl'
            p.write_text('\n'.join(json.dumps(r) for r in records))
            return v.timing(p,1)

    def test_valid_clock(self): self.assertEqual(len(self.clock()),16)

    def test_missing(self):
        with self.assertRaises(ValueError): self.clock(lambda r:r.pop())

    def test_duplicate(self):
        with self.assertRaises(ValueError): self.clock(lambda r:r.append(r[-1]))

    def test_reversed(self):
        with self.assertRaises(ValueError): self.clock(lambda r:r[-1].update(ns=1))

    def test_unbounded(self):
        with self.assertRaises(ValueError): self.clock(lambda r:r[-1].update(ns=61_000_000_000))

    def test_wrong_visual_score(self):
        with patch.object(v,'crop_hash',return_value=v.SCORE_RGB[78]):
            with self.assertRaisesRegex(ValueError,'visual SCORE'):
                v.visual([],73,v.fixture_boxes())

    def test_stale_visual_board(self):
        rows=[bytes((32,52,84))*1080]*2340
        with patch.object(v,'crop_hash',return_value=v.SCORE_RGB[73]):
            with self.assertRaisesRegex(ValueError,'cell 1'):
                v.visual(rows,73,v.fixture_boxes())

    def test_missing_archive_file(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaises(OSError): v.verify(d,1,73)

if __name__=='__main__':
    unittest.main(verbosity=2)
