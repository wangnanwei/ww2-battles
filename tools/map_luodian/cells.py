"""Final terrain of the Luodian map. Reads out/grid.json (first judgement from the old map) and out/geo.json, writes cells.json.
Rules agreed with the player: country roads ("D") count as roads for infantry; a few villages are added in the west."""
import json,math,sys
D=sys.argv[1] if len(sys.argv)>1 else '.'
q=json.load(open(D+'/grid.json'));t=[list(r) for r in q['terrain']];sh=q['village_share'];NAMED={tuple(p['cell']) for p in q['指定为村庄的格']}
def dist(a,b):
    ax=a[0]-(a[1]-(a[1]&1))//2;bx=b[0]-(b[1]-(b[1]&1))//2;dq=ax-bx;dr=a[1]-b[1];return (abs(dq)+abs(dr)+abs(dq+dr))//2
ROADS={ # country roads that armies use; the lines are in geo.json
'川沙镇—罗店大路':[(17,5),(17,6),(16,7),(16,8),(15,10),(14,11),(15,12),(14,13),(15,14),(14,15),(15,16),(14,17),(15,18),(14,19)],
'长寿桥—沈宅':[(10,5),(11,5),(12,4),(12,3),(13,3)],
'罗店—月浦小路':[(14,20),(17,20),(18,20),(19,20),(20,20),(21,20),(22,20),(22,19),(23,19)],
'新镇—月浦大路':[(24,19),(25,18),(26,18),(28,18)],
'盛桥—月浦大路':[(23,6),(23,7),(24,8),(25,10),(25,11),(26,12),(26,13),(27,14),(27,15),(29,16),(28,17),(29,17)],
'江堤路':[(15,2),(16,2),(17,3),(19,4),(20,4),(20,5),(21,5)]}
for l in ROADS.values():
    for c,r in l:
        assert t[r][c] in 'AC',(c,r,t[r][c]);t[r][c]='D'
# the south-east of the old sheets shows many more houses than the west: thin out the poorest cells there
for r in range(21,30):
    for c in range(18,31):
        if t[r][c]=='V' and sh[r][c]<.068 and (c,r) not in NAMED:t[r][c]='A'
for c,r in((11,10),(16,14)):t[r][c]='V'      # villages named in the sources
V=lambda:[(c,r) for r in range(30) for c in range(31) if t[r][c] in 'VT']
add=[]
for s,c,r in sorted(((sh[r][c],c,r) for r in range(3,20) for c in range(1,12) if t[r][c]=='A'),reverse=True):
    if len(add)<9 and all(dist((c,r),v)>1 for v in V()):t[r][c]='V';add.append((c,r))
rows=[''.join(r) for r in t];n={}
for r in rows:
    for x in r:n[x]=n.get(x,0)+1
print({k:'%d %.0f%%'%(v,v/9.3) for k,v in n.items()});print('补的村',add);print('\n'.join('%2d %s'%x for x in enumerate(rows)))
json.dump({'terrain':rows,'added':add,'roads':list(ROADS)},open(D+'/cells.json','w'),ensure_ascii=False)
