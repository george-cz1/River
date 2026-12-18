"""Summarize anonymous choices after exporting a local blind review."""
import json,sys,collections,pathlib
key=json.loads((pathlib.Path(__file__).resolve().parents[2]/'docs/product/benchmark/key.json').read_text())
report=json.loads(pathlib.Path(sys.argv[1]).read_text())
if report.get("version")!=1: raise ValueError("Different review version")
scores=collections.Counter()
reasons=collections.defaultdict(collections.Counter)
for case,vote in report['votes'].items():
    pick=vote.get('pick')
    if not pick:continue
    if pick in ('Tie','None'):name=pick
    else:name=key[case][['A','B','C'].index(pick)]
    scores[name]+=1
    reasons[name].update(vote['reasons'])
print(sum(scores.values()),'reviewed')
for name in ('Luna','Sol','Astra','Tie','None'):
    print(name, scores[name], '· reasons',dict(reasons[name]))
