"""Synthetic tests, not Android device evidence."""
import re
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from native_ui_selector import PACKAGE, classic, parse, select


def node(label, bounds='[10,20][110,60]', **attrs):
    defaults = {'package': PACKAGE, 'enabled': 'true', 'clickable': 'true', 'bounds': bounds, 'text': label}
    defaults.update(attrs)
    return ET.Element('node', defaults)


def tree(*nodes):
    root = ET.Element('hierarchy', rotation='0')
    root.extend(nodes)
    return root


def legacy(root, needle):
    for n in root.iter('node'):
        if needle.upper() in (n.get('text','')+' '+n.get('content-desc','')).upper():
            b = list(map(int, re.findall(r'\d+', n.get('bounds',''))))
            if len(b) == 4:
                return ((b[0]+b[2])//2, (b[1]+b[3])//2)
    return None


def gameplay(score='73'):
    return tree(*(node(label, clickable='false') for label in ('CLASSIC','Pause','Drop cell row 8 column 8','Tray slot 2',f'SCORE {score}','BEST 100')))


class SelectorTests(unittest.TestCase):
    def action(self, root):
        return select(root,'PLAY',320,640,'action')[0]

    def reject(self, root):
        with self.assertRaises(ValueError):
            self.action(root)

    def test_01_substring(self):
        root = tree(node('HOW TO PLAY'),node('PLAY','[120,20][220,60]'))
        self.assertEqual(legacy(root,'PLAY'),(60,40))
        self.assertEqual(self.action(root),(170,40))

    def test_02_home_score_false_positive(self):
        root = tree(node('SAVED RUN • SCORE 73 • BEST 100'),node('PLAY'))
        self.assertEqual(legacy(root,'SCORE 73'),(60,40))
        with self.assertRaises(ValueError):
            classic(root,73,320,640)

    def test_03_disabled(self):
        root=tree(node('PLAY',enabled='false',clickable='false'))
        self.assertEqual(legacy(root,'PLAY'),(60,40))
        self.reject(root)

    def test_04_negative_bounds(self):
        root=tree(node('PLAY','[-40,10][-20,30]'))
        self.assertEqual(legacy(root,'PLAY'),(30,20))
        self.reject(root)

    def test_05_zero_area(self):
        root=tree(node('PLAY','[0,0][0,0]'))
        self.assertEqual(legacy(root,'PLAY'),(0,0))
        self.reject(root)

    def test_06_duplicate(self):
        root=tree(node('PLAY'),node('PLAY','[120,20][220,60]'))
        self.assertEqual(legacy(root,'PLAY'),(60,40))
        self.reject(root)

    def test_07_wrong_package(self):
        self.reject(tree(node('PLAY',package='other')))

    def test_08_outside(self):
        self.reject(tree(node('PLAY','[310,20][410,60]')))

    def test_09_semantic_not_clickable(self):
        root=tree(node('Tray slot 2',clickable='false'))
        self.assertEqual(select(root,'Tray slot 2',320,640)[0],(60,40))

    def test_10_clickable_ancestor(self):
        parent=node('')
        parent.append(node('PLAY',clickable='false'))
        self.assertEqual(self.action(tree(parent)),(60,40))

    def test_11_dedup_same_action(self):
        parent=node('PLAY')
        parent.append(node('PLAY',clickable='false'))
        self.assertEqual(self.action(tree(parent)),(60,40))

    def test_12_content_desc(self):
        self.assertEqual(self.action(tree(node('',**{'content-desc':'  play  '}))),(60,40))

    def test_13_classic_scores(self):
        for score in (73,78):
            classic(gameplay(str(score)),score,320,640)

    def test_14_classic_missing_marker(self):
        root=gameplay(); root.remove(root[1])
        with self.assertRaises(ValueError):
            classic(root,73,320,640)

    def test_15_classic_home_marker(self):
        root=gameplay(); root.append(node('PLAY'))
        with self.assertRaises(ValueError):
            classic(root,73,320,640)

    def test_16_parse_invalid(self):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/'window.xml'
            for content in ('','<broken>','<hierarchy/>'):
                p.write_text(content)
                with self.assertRaises((ValueError,ET.ParseError)):
                    parse(p)

    def test_17_hidden(self):
        self.reject(tree(node('PLAY',**{'visible-to-user':'false'})))

    def test_18_wrong_score(self):
        with self.assertRaises(ValueError):
            classic(gameplay('78'),73,320,640)


if __name__ == '__main__':
    unittest.main(verbosity=2)
