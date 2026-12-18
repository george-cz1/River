import itertools, json, math, statistics, os, pathlib, random, subprocess, collections, sys, csv, hashlib
from cases import load
from pathlib import Path
os.chdir(Path(__file__).parent)
models=['gpt-6-luna','gpt-6.2-sol','gpt-6.3-astra']
names=['Luna','Sol','Astra']
prices=[(.1,.01,.5),(2,.1,10),(8,.4,40)]
scenes=load()
assert len(scenes)==100 and collections.Counter(x['person'] for x in scenes)==dict.fromkeys(['Arjun','Neha','Maya','Sarah','Daniel'],20)
cases={c['id']:c for c in scenes}
binary=Path(os.getenv('TMPDIR','/tmp'))/'river-benchmark'
def swift(rows,*args):
    return json.loads(subprocess.check_output([str(binary),*args],input=json.dumps(rows).encode()))
inputs=swift(scenes)
hashes={}
for r in inputs:
    items=[('systemPrompt',r['systemPrompt']),('brainDump',r['brainDump'])]
    hashes[r['id']]={hashlib.sha256(json.dumps(dict(pairs),ensure_ascii=False,separators=(',',':')).encode()).hexdigest() for pairs in [items,items[::-1]]}
rows=[json.loads(line) for line in Path('responses.jsonl').read_text().splitlines()]
modes=swift([dict(message=cases[r['id']]['message'],raw=r['raw']) for r in rows],'--read')
answers={}
for r,mode in zip(rows,modes):
    k=r['id'],r['model']
    assert k not in answers and r['hash'] in hashes[r['id']],k
    c=cases[r['id']]
    try: data=json.loads(r['raw'])
    except ValueError: data={'reply':r['raw']}
    tasks=data.get('tasks') or []
    thoughts=data.get('thoughts') or []
    usage=r['usage']
    i,cached,o=usage['input'],usage.get('cached',0),usage['output']
    a,b,d=prices[models.index(r['model'])]
    cost=((i-cached)*a+cached*b+o*d)/1e6
    actions=len(tasks) if mode=='save' else 0
    answers[k]=dict(mode=mode,proposed=tasks,notes=thoughts,reply=data.get('reply',''),actions=actions,
        correct=mode not in ['review','rejected'] and actions==int(c['expected']),
        extra=max(0,actions-int(c['expected'])),missing=max(0,int(c['expected'])-actions),
        ms=r['ms'],cost=cost,cold=(i*a+o*d)/1e6,thread=data.get('thread'),candidates=data.get('candidates') or [])
def stats(m):
    sub=[v for (_,model),v in answers.items() if model==m]
    if not sub:return {}
    lat=sorted(v['ms']/1000 for v in sub)
    count=lambda key:sum(r[key] for r in sub)
    return dict(n=len(sub),valid=sum(r['mode']!='rejected' for r in sub),match=count('correct'),extra=count('extra'),missed=count('missing'),
        p50=round(statistics.median(lat),2),p95=round(lat[math.ceil(.95*len(lat))-1],2),
        cost=round(count('cost'),6),uncached=round(count('cold'),6))
summary={m:stats(m) for m in models}
print(summary)
if '--inspect' in sys.argv:
    for (id,m),v in sorted(answers.items()):
        if not v['correct']: print(id,m,v['mode'],v['actions'],v['reply'][:88])
    sys.exit()
if '--preview' in sys.argv:
    scenes=[c for c in scenes if all((c['id'],m) in answers for m in models)]
else:
    assert len(answers)==300
out=Path('/private/tmp/RiverDialogueQA/preview') if '--preview' in sys.argv else Path('../../docs/product/benchmark')
out.mkdir(exist_ok=True)
(out/'metrics.json').write_text(json.dumps(summary,indent=2))
with (out/'audit.csv').open('w') as f:
    w=csv.writer(f)
    w.writerow(['Case','Group','Profile','Model','Stream mode','Expected tasks','Returned tasks','Accepted count matches','Raw notes','Seconds','Est USD','Review criteria'])
    for (id,m),v in sorted(answers.items()):
        c=cases[id]
        w.writerow([id,c['group'],c['person'],m,v['mode'],c['expected'],len(v['proposed']),v['correct'],len(v['notes']),v['ms']/1000,round(v['cost'],7),c['guide']])
# Draw one case from each group per pass. Each pass covers each person four times.
rng=random.Random(14315)
order=[i*5+(i+passNo)%5 for passNo in range(5) for i in range(20)]
review=[]; key={}
# Nearly equal A/B/C exposure for the first 20 and each subsequent pass.
perms=list(itertools.permutations(range(3)))
placements=[]
for _ in range(5):
    block=perms*3+[(0,1,2),(2,0,1)]
    rng.shuffle(block)
    placements.extend(block)
for i in order:
    if i>=len(scenes):continue
    c=scenes[i]
    ids=placements[len(review)]
    key[c['id']]=[names[j] for j in ids]
    variants=[]
    for j in ids:
        v=answers[c['id'],models[j]]
        variants.append({k:v[k] for k in ['reply','proposed','notes','mode','thread','candidates']})
    review.append({**{k:v for k,v in c.items() if k not in ('expected','guide')},'variants':variants})
(out/'key.json').write_text(json.dumps(key,indent=1))
page=Path('review.template').read_text().replace('/*SCENARIOS*/',json.dumps(review,ensure_ascii=False).replace('<','\\u003c'))
(out/'review.html').write_text(page)
