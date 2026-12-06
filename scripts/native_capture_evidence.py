"""D008d: strict test-only evidence for the pinned 1080x2340 native fixture."""
import hashlib
import json
import struct
import sys
import time
import zlib
from pathlib import Path
from native_ui_selector import classic, parse, select

SIZE = (1080, 2340)
SIG = b'\x89PNG\r\n\x1a\n'
SCORE_BOX = (793,312,1025,384)
SCORE_RGB = {
    73: 'fb13379e87aea05da80dfb0440f1152b92800073232028bf3e541be6dc838d43',
    78: '23e8c40702d603df2273f393ce3245e69ac2e42ebf7987c61cbce726bcb3253c',
}
EARLY = ('pre_xml_begin','pre_xml_end','pre_png_begin','pre_png_end',
         'tap_begin','tap_end','early_png_begin','early_png_end',
         'later_xml_begin','later_xml_end')
BRACKET = ('before_xml_begin','before_xml_end','png_begin','png_end',
           'after_xml_begin','after_xml_end')

def require(ok, message):
    if not ok:
        raise ValueError(message)

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def paeth(a,b,c):
    p=a+b-c
    x,y,z=abs(p-a),abs(p-b),abs(p-c)
    return a if x<=y and x<=z else b if y<=z else c

def decode_png(data, expected):
    """Validate all chunk CRCs and bounded, complete RGB/RGBA scanlines."""
    require(len(data)<=20_000_000 and data[:8]==SIG,'PNG signature/size')
    pos,header,ended=8,None,False
    blocks=[]
    closed=False
    while pos<len(data):
        require(pos+12<=len(data),'truncated PNG chunk')
        n=struct.unpack_from('>I',data,pos)[0]
        kind=data[pos+4:pos+8]
        end=pos+12+n
        require(end<=len(data),'truncated PNG payload')
        payload=data[pos+8:pos+8+n]
        require(zlib.crc32(kind+payload)==struct.unpack_from('>I',data,end-4)[0],
                'PNG CRC mismatch')
        if header is None:
            require(kind==b'IHDR' and n==13,'PNG IHDR missing')
            header=struct.unpack('>IIBBBBB',payload)
            w,h,depth,ctype,comp,filt,interlace=header
            require((w,h)==expected and 0<w<=1080 and 0<h<=2340,'PNG viewport mismatch')
            require(depth==8 and ctype in (2,6) and comp==filt==interlace==0,
                    'unsupported native PNG format')
        elif kind==b'IDAT':
            require(not closed,'noncontiguous IDAT')
            blocks.append(payload)
        elif kind==b'IEND':
            require(n==0 and blocks and end==len(data),'invalid PNG end')
            ended=True
            break
        else:
            require(kind!=b'IHDR' and kind[0]&32,'unexpected critical PNG chunk')
            if blocks:
                closed=True
        pos=end
    require(ended,'missing IEND')
    bpp=4 if ctype==6 else 3
    stride=w*bpp
    length=h*(stride+1)
    stream=zlib.decompressobj()
    raw=stream.decompress(b''.join(blocks),length+1)
    require(len(raw)==length and stream.eof and not stream.unused_data and
            not stream.unconsumed_tail,'PNG inflated length/stream mismatch')
    rows=[]
    prev=bytearray(stride)
    for y in range(h):
        off=y*(stride+1)
        mode=raw[off]
        row=bytearray(raw[off+1:off+1+stride])
        require(mode<=4,'invalid PNG filter')
        if mode==2:
            row=bytearray((a+b)&255 for a,b in zip(row,prev))
        elif mode:
            for x in range(stride):
                a=row[x-bpp] if x>=bpp else 0
                b=prev[x]
                c=prev[x-bpp] if x>=bpp else 0
                pred=a if mode==1 else (a+b)//2 if mode==3 else paeth(a,b,c)
                row[x]=(row[x]+pred)&255
        if bpp==4:
            require(row[3::4]==b'\xff'*w,'unexpected translucent native frame')
            rgb=bytearray(w*3)
            for c in range(3):
                rgb[c::3]=row[c::4]
            rows.append(bytes(rgb))
        else:
            rows.append(bytes(row))
        prev=row
    return rows

def crop_hash(rows,box):
    x,y,X,Y=box
    return hashlib.sha256(b''.join(r[3*x:3*X] for r in rows[y:Y])).hexdigest()

def fixture_boxes():
    return [(44+c*124,439+r*124,168+c*124,563+r*124)
            for r in range(8) for c in range(8)]

def visual(rows,score,boxes):
    require(score in SCORE_RGB and boxes==fixture_boxes(),'fixture geometry mismatch')
    require(crop_hash(rows,SCORE_BOX)==SCORE_RGB[score],'visual SCORE mismatch')
    for i,(x,y,X,Y) in enumerate(boxes):
        cx,cy=(x+X)//2,(y+Y)//2
        color=bytes((45,226,230) if i==0 or (score==78 and i==63) else (32,52,84))
        require(all(rows[yy][3*xx:3*xx+3]==color for yy in range(cy-1,cy+2)
                    for xx in range(cx-1,cx+2)),f'visual board mismatch cell {i+1}')

def geometry(path,score):
    root=parse(path)
    classic(root,score,*SIZE)
    require(select(root,f'SCORE {score}',*SIZE)[2]==SCORE_BOX,'score bounds mismatch')
    boxes=[select(root,f'Drop cell row {r} column {c}',*SIZE)[2]
           for r in range(1,9) for c in range(1,9)]
    require(boxes==fixture_boxes(),'board fixture geometry mismatch')
    return boxes

def timing(path,attempt):
    records=[json.loads(line) for line in Path(path).read_text().splitlines()]
    require(all(type(r['attempt']) is int and r['attempt'] in range(4) and
                r['event'] in (EARLY if r['attempt']==0 else BRACKET)
                for r in records),'invalid event')
    all_ns=[r['ns'] for r in records]
    require(all(type(n) is int and n>0 for n in all_ns),'invalid monotonic time')
    require(all(a<b for a,b in zip(all_ns,all_ns[1:])),'monotonic order mismatch')
    wanted=[(0,e) for e in EARLY]+[(attempt,e) for e in BRACKET]
    chosen=[(r['attempt'],r['event'],r['ns']) for r in records
            if r['attempt'] in (0,attempt)]
    require([(a,e) for a,e,_ in chosen]==wanted,'missing/duplicate/out-of-order events')
    require(chosen[-1][2]-chosen[-6][2]<=60_000_000_000,'bracket exceeds 60s')
    return chosen

def verify(directory,attempt,score):
    require(attempt in (1,2,3) and score in SCORE_RGB,'unexpected fixture')
    root=Path(directory)
    folder=root/f'attempt-{attempt}'
    clock=timing(root/'timing.jsonl',attempt)
    before,after=folder/'before.xml',folder/'after.xml'
    boxes=geometry(before,score)
    require(boxes==geometry(after,score),'XML bracket geometry changed')
    # Early frames are diagnostic only; never infer their route from later XML.
    for name in ('pre.png','early-post-input.png'):
        decode_png((root/name).read_bytes(),SIZE)
    select(parse(root/'pre.xml'),'PLAY',*SIZE,'action')
    parse(root/'later-post-input.xml')
    png=folder/'frame.png'
    visual(decode_png(png.read_bytes(),SIZE),score,boxes)
    result={'contract':'D008d-v1','score':score,'viewport':list(SIZE),
            'attempt':attempt,'clock':'host monotonic_ns, not display latency',
            'bracketNs':clock[-1][2]-clock[-6][2],
            'scoreRgbSha256':SCORE_RGB[score],'boardCells':64,
            'files':{str(p.relative_to(root)):sha(p) for p in
                     (root/'timing.jsonl',root/'pre.png',root/'early-post-input.png',
                      root/'pre.xml',root/'later-post-input.xml',before,png,after)}}
    (folder/'verified.json').write_text(json.dumps(result,sort_keys=True)+'\n')
    print('D008D-BRACKET-PASS',json.dumps(result,sort_keys=True))

def negative_controls(directory):
    """Actual captured frames, not fabricated screenshot acceptance evidence."""
    root=Path(directory)
    good=(root/'02-real-android-gameplay-score73.png').read_bytes()
    wrong=(root/'05-real-android-gameplay-drag-restored.png').read_bytes()
    stale=(root/'diagnostics/first-pre-tap.png').read_bytes()
    small=(root/'responsive-393x873.png').read_bytes()
    boxes=geometry(root/'diagnostics/first-accepted.xml',73)
    visual(decode_png(good,SIZE),73,boxes)
    corrupt=bytearray(good)
    corrupt[40]^=1
    cases={'stale-home':stale,'wrong-score':wrong,'wrong-viewport':small,
           'truncated':good[:20000],'crc':bytes(corrupt)}
    for label,data in cases.items():
        try:
            visual(decode_png(data,SIZE),73,boxes)
        except ValueError as e:
            print('D008D-NEGATIVE-PASS',label,str(e))
        else:
            raise ValueError('accepted invalid evidence: '+label)
    print('D008D-ACTUAL-CONTROLS-PASS valid=1 rejected=5')

def main():
    mode,directory=sys.argv[1:3]
    root=Path(directory)
    if mode=='stamp':
        attempt,event=int(sys.argv[3]),sys.argv[4]
        require((attempt==0 and event in EARLY) or
                (attempt in (1,2,3) and event in BRACKET),'unknown event')
        root.mkdir(parents=True,exist_ok=True)
        with (root/'timing.jsonl').open('a') as f:
            f.write(json.dumps({'attempt':attempt,'event':event,'ns':time.monotonic_ns()})+'\n')
    elif mode=='verify':
        verify(root,int(sys.argv[3]),int(sys.argv[4]))
    elif mode=='negative-controls':
        negative_controls(root)
    else:
        raise ValueError('unknown mode')

if __name__=='__main__':
    main()
