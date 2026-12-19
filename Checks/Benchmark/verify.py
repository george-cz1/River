"""Check the offline exercise, answer map and sample export without live requests."""
import collections, json, pathlib, subprocess, tempfile, os
from cases import load
os.chdir(pathlib.Path(__file__).parent)
folder=pathlib.Path('../../docs/product/benchmark')
key=json.loads((folder/'key.json').read_text())
html=(folder/'review.html').read_text()
cases=json.loads(html.split('const data=',1)[1].split(';\nconst $=',1)[0])
assert len(cases)==100 and len(key)==100
assert len(set(x['group'] for x in cases[:20]))==20
assert set(collections.Counter(x['person'] for x in cases[:20]).values())=={4}
assert not any(x in html for x in ('gpt-6','Astra','Sol ·','Luna','rv1_','OPENAI_API_KEY'))
raw={(r['id'],r['model'].split('-')[-1].title()):json.loads(r['raw']) for r in map(json.loads,open('responses.jsonl'))}
for c in cases:
    assert 'guide' not in c and 'expected' not in c
    for m,v in zip(key[c['id']],c['variants']):
        assert raw[c['id'],m]['reply']==v['reply']
with tempfile.NamedTemporaryFile(mode='w') as t:
    json.dump({'version':1,'votes':{c['id']:{'pick':'ABC'[key[c['id']].index('Sol')],'reasons':[]} for c in cases[:20]}},t)
    t.flush()
    assert 'Sol 20 ' in subprocess.check_output(['python3','votes.py',t.name],text=True)
print('All 300 replies match the hidden answer key. First 20 balanced. Vote tally passed.')
