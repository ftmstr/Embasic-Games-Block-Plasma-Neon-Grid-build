"""Test-only Android UIAutomator selection; fail closed on ambiguous targets."""
import argparse
import re
import sys
import xml.etree.ElementTree as ET

PACKAGE = 'com.embasicgames.block_plasma_neon_grid'


def normalize(value):
    return ' '.join(value.split()).casefold()


def parse(path):
    root = ET.parse(path).getroot()
    if root.tag != 'hierarchy' or not list(root.iter('node')):
        raise ValueError('empty or invalid hierarchy')
    if root.get('rotation', '0') != '0':
        raise ValueError('unexpected non-portrait hierarchy')
    return root


def bounds(node, width, height):
    match = re.fullmatch(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', node.get('bounds', ''))
    if not match:
        raise ValueError('invalid bounds')
    x1, y1, x2, y2 = map(int, match.groups())
    if not (0 <= x1 < x2 <= width and 0 <= y1 < y2 <= height):
        raise ValueError('bounds outside viewport or zero area')
    return x1, y1, x2, y2


def labels(node):
    return {normalize(node.get(key, '')) for key in ('text', 'content-desc')}


def select(root, label, width, height, role='semantic'):
    parents = {child: parent for parent in root.iter() for child in parent}
    hits = []
    for node in root.iter('node'):
        if node.get('package') != PACKAGE or normalize(label) not in labels(node):
            continue
        if node.get('enabled') != 'true' or node.get('visible-to-user') == 'false':
            continue
        target = node
        if role == 'action':
            while target.tag == 'node' and target.get('clickable') != 'true':
                target = parents[target]
            if target.tag != 'node' or target.get('package') != PACKAGE or target.get('enabled') != 'true' or target.get('visible-to-user') == 'false':
                continue
        try:
            box = bounds(target, width, height)
            child = bounds(node, width, height)
        except ValueError:
            continue
        if not (box[0] <= child[0] < child[2] <= box[2] and box[1] <= child[1] < child[3] <= box[3]):
            continue
        if not any(target is hit[0] for hit in hits):
            hits.append((target, box))
    if len(hits) != 1:
        raise ValueError(f'{role} {label!r}: expected one eligible node, found {len(hits)}')
    node, box = hits[0]
    return ((box[0]+box[2])//2, (box[1]+box[3])//2), node, box


def classic(root, score, width, height):
    # The same fresh hierarchy must contain a gameplay-specific marker set.
    for label in ('CLASSIC', 'Pause', 'Drop cell row 8 column 8', 'Tray slot 2', f'SCORE {score}', 'BEST 100'):
        select(root, label, width, height)
    blocked = {normalize(label) for label in ('PLAY', 'NEW GAME', 'HOW TO PLAY', 'START NEW GAME')}
    if any(node.get('package') == PACKAGE and labels(node) & blocked for node in root.iter('node')):
        raise ValueError('home/help/reset marker present in gameplay hierarchy')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('xml')
    parser.add_argument('mode', choices=['validate', 'action', 'semantic', 'classic'])
    parser.add_argument('width', type=int)
    parser.add_argument('height', type=int)
    parser.add_argument('label', nargs='?', default='')
    args = parser.parse_args()
    try:
        root = parse(args.xml)
        if args.mode == 'validate':
            return 0
        if args.mode == 'classic':
            classic(root, int(args.label), args.width, args.height)
            return 0
        point, node, box = select(root, args.label, args.width, args.height, args.mode)
        print(*point)
        print(f'SMOKE-SELECT role={args.mode} label={args.label!r} bounds={box} point={point} clickable={node.get("clickable")} enabled={node.get("enabled")} package={node.get("package")}', file=sys.stderr)
        return 0
    except (OSError, ET.ParseError, ValueError) as error:
        print(f'SMOKE-SELECT-FAIL: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
