import json,pathlib
people = [
 ("Arjun","Asia/Kolkata","I run a small business and have several side projects."),
 ("Neha","Asia/Kolkata","I consult independently. Long lists can make it hard to start."),
 ("Maya","Asia/Kolkata","I am an independent designer. I collect ideas for personal and client work."),
 ("Sarah","Europe/London","I juggle work and school runs with my partner."),
 ("Daniel","America/New_York","I manage a product team and often resume work between meetings.")]
def load():
    cases=[]
    for n,line in enumerate(pathlib.Path(__file__).with_name("scenarios.txt").read_text().splitlines()):
        if not line.strip():continue
        if line.startswith("#"):
            group=line[1:].strip()
            continue
        name,zone,profile=people[len(cases)%5]
        message,expected,guide,*extra=line.split("|")
        recent=[]; memories=[]; opening=None
        for item in extra:
            k,v=item.split(":",1)
            if k=="turn":
                person,river=v.split("~")
                recent.append(dict(person=person,river=river))
            elif k=="opening": opening=v
            elif k=="task": memories.append(dict(kind="openTask",title=v))
            else: memories.append(dict(kind=k,person=v,daysAgo="3",minutesAgo="4320"))
        assert len(recent)<=4 and len(memories)<=2 and len(message)>8 and guide, n
        cases.append(dict(id=f"R{len(cases)+1:03}",group=group,person=name,zone=zone,profile=profile,message=message,expected=expected,guide=guide,recent=recent,memories=memories,opening=opening))
    assert len(set(c['message'] for c in cases))==len(cases)
    return cases
if __name__=='__main__': print(json.dumps(load(),ensure_ascii=False))
