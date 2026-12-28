"""Run from repository root after preparing nflverse files as described in Research/README.md."""
import csv,glob,json,re,math
from collections import defaultdict,Counter
from statistics import mean
def read(path):return csv.DictReader(open(path))
def num(s):
    try:return float(s)
    except:return 0.
def key(t):return {'SD':'LAC','STL':'LA','OAK':'LV','LAR':'LA','JAC':'JAX','WSH':'WAS'}.get(t,t)
def name(t):return re.sub(r'[^a-z]','',re.sub(r' (jr\.?|sr\.?|ii|iii|iv)$','',t.lower()))
def avg(l):return mean(l) if l else 0
full={r['game_id']:r for r in read('work/fullnfl.csv')}
games=sorted(read('games.csv'),key=lambda r:(r['gameday'],r['gametime'],r['game_id']))
schedule={}
for r in games:
    if full[r['game_id']]['game_type']=='REG':
        for t,o in [('home_team','away_team'),('away_team','home_team')]:
            schedule[int(r['season']),int(r['week']),key(r[t])]=key(r[o])
plays={};outs=defaultdict(set);snaps=defaultdict(dict)
for path in glob.glob('work/invest/*.gz.json'):
    for k,v in json.load(open(path)).items():
        gid,t=k.split('|');plays[gid,key(t)]=Counter(v)
for path in glob.glob('work/invest/injuries*.csv'):
    for r in read(path):
        if r['report_status']=='Out':outs[int(r['season']),int(r['week']),key(r['team'])].add(name(r['full_name']))
for path in glob.glob('work/invest/snap*.csv'):
    for r in read(path):
        snaps[r['game_id'],key(r['team'])][name(r['player'])]=(r['position'],max(num(r['offense_pct']),num(r['defense_pct'])))
zones={t:i for i,s in enumerate(['SF LA SEA LAC LV','DEN ARI','KC MIN CHI GB DAL HOU NO TEN','NYJ NYG BUF NE MIA BAL CIN CLE PIT IND JAX PHI WAS CAR TB ATL DET']) for t in s.split()}
line={'OL','OT','T','C','G','OG','LT','RT','LG','RG'}
history=defaultdict(list);ratings=defaultdict(lambda:[0.,0.]);base=21.5;year=0;data=[]
quarterbacks=defaultdict(list);refs=defaultdict(list);penalties={(r['game_id'],key(r['team'])):num(r['penalty_yards']) for path in glob.glob('work/factors/*.csv') for r in read(path)}
def features(t,opp):
    l=history[t][-12:];other=history[opp][-12:]
    def rate(l,side,k,n):return sum(v[side][k] for v in l)/max(1,sum(v[side][n] for v in l))
    def pair(k,n):return [rate(l,i,k,n) for i in (0,1)]
    def match(l,other):return rate(l,0,'pass','n')*rate(other,1,'passepa','pass')+rate(l,0,'run','n')*rate(other,1,'runepa','run')
    out=outs[y,w,t];past=[v[2] for v in l[-4:]]
    losses=[0.,0.,0.]
    for player in out:
        usage=[r.get(player,('',0)) for r in past]
        if usage:
            pos=next((p for p,v in reversed(usage) if p),'')
            losses[0 if pos in line else 1 if pos=='QB' else 2]+=avg([v for p,v in usage])
    lines=[{p for p,(pos,v) in r.items() if pos in line and v>=.5} for r in past]
    changes=avg([len(a^b) for a,b in zip(lines,lines[1:])])
    records=[v[3] for v in history[t] if v[4]==y]
    # Late-season bubble, not mathematical elimination.
    bubble=int(w>=15 and records and .4<=avg(records)<=.6 or 0)
    return {'redzone':pair('td','rz'),'success':pair('success','n'),'hit_sack':pair('pepa','pressure')+pair('pressure','pass'),
            'halves':[rate(l,i,'Half2epa','Half2')-rate(l,i,'Half1epa','Half1') for i in (0,1)],
            'special':[avg([v[0]['special'] for v in l])],'fourth':pair('go','fourth'),
            'matchup':[match(l,other)],'line':[changes,losses[0]],'out':[len(out)]+losses,'bubble':[bubble],
            'ref':[avg([v[5] for v in l])*avg(refs[z['referee']][-32:]) if z['referee'] else 0]}
for g in games:
    if not g['home_score']:continue
    gid=g['game_id'];z=full[gid];y=int(g['season']);w=int(g['week'])
    if year!=y:
        for t in ratings:ratings[t]=[v*.62 for v in ratings[t]]
        year=y
    a,h=[key(g[s+'_team']) for s in ('away','home')]
    edge=0 if g['location']=='Neutral' else .95
    hs=base+ratings[h][0]-ratings[a][1]+edge;as_=base+ratings[a][0]-ratings[h][1]-edge
    m=int(g['home_score'])-int(g['away_score'])
    if y>=2013 and z['game_type']=='REG' and m:
        u,v=features(h,a),features(a,h)
        fs={k:[i-j for i,j in zip(u[k],v[k])] for k in u}
        delta=zones[h]-zones[a] if edge else 0
        fs['travel']=[abs(delta),delta,int(delta>=2 and g['gametime']<'15:00')]
        def record(t):
            return avg([r[3] for r in history[t] if r[4]==y and r[6]<w])
        fav,dog=(h,a) if hs>as_ else (a,h)
        nextteam=schedule.get((y,w+1,fav))
        trap=bool(nextteam and abs(hs-as_)>=7 and w>=6 and record(dog)<.5 and record(nextteam)>=.6)
        fs['lookahead']=[(1 if fav==h else -1)*int(trap)]
        fs['combined']=fs['hit_sack']+fs['line']
        fs['continuity']=[fs['line'][0]]
        fs['ol_out']=[fs['line'][1]]
        def qb_profile(q):
            last=quarterbacks[q][-32:]
            hit=sum(x['pressure'] for x,wind in last)
            bad=[x for x,wind in last if wind>=12]
            return (sum(x['pepa'] for x,wind in last)/(hit+15),sum(x['passepa'] for x in bad)/(sum(x['pass'] for x in bad)+100))
        hp,hw=qb_profile(z['home_qb_id']);ap,aw=qb_profile(z['away_qb_id'])
        fs['qb_hit']=[hp-ap]
        fs['wind_scenario']=[(hw-aw)*int(num(z['wind'])>=12)]
        data.append((y,m,hs-as_,fs))
    if y>=2012:
        for t,side in [(a,'away'),(h,'home')]:
            q=z[side+'_qb_id']
            if q:quarterbacks[q].append((plays.get((gid,t),Counter()),num(z['wind'])))
        for t,o,margin in [(a,h,-m),(h,a,m)]:
            history[t].append((plays.get((gid,t),Counter()),plays.get((gid,o),Counter()),snaps[gid,t],float(margin>0),y,penalties.get((gid,t),0),w))
        if z['referee']:refs[z['referee']].append(penalties.get((gid,a),0)+penalties.get((gid,h),0))
    e=max(-22,min(22,int(g['home_score'])-hs));f=max(-22,min(22,int(g['away_score'])-as_))
    ratings[h][0]+=.084*e;ratings[h][1]-=.061*f;ratings[a][0]+=.084*f;ratings[a][1]-=.061*e
    base+=.006*((int(g['home_score'])+int(g['away_score']))/2-base)
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def fit(k):
    train=[(f[k],m-b) for y,m,b,f in data if y<=2022]
    cols=list(zip(*(x for x,m in train)));target=[m for x,m in train];n=len(cols)
    mat=[[dot(a,b)*(1.02 if a is b else 1) for b in cols]+[dot(a,target)] for a in cols]
    for i in range(n):
        p=mat[i][i];mat[i]=[v/p for v in mat[i]]
        for j in range(n):
            if j!=i:mat[j]=[x-mat[j][i]*z for x,z in zip(mat[j],mat[i])]
    return [row[-1] for row in mat]
print('Training games',sum(y<=2022 for y,*_ in data))
for k in ['baseline']+list(data[-1][-1]):
    weights=fit(k) if k!='baseline' else []
    print(k,end=' ')
    for lo,hi in [(2023,2025),(2026,2026)]:
        pred=[(m,b+dot(weights,f.get(k,[]))) for y,m,b,f in data if lo<=y<=hi]
        print(sum(m*p>0 for m,p in pred),len(pred),round(mean((.5*math.erfc(-p/13.5/math.sqrt(2))-(m>0))**2 for m,p in pred),5),end=' ')
    print()

print('Pressure weights',fit('hit_sack'))
