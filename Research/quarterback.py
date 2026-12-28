"""Fit and grade the starting quarterback adjustment. Run from the repository root. Uses the bundled games.csv only.

Every setting is fitted on 2006-22, then graded on 2023-25 and 2026 without refitting.
"""
import csv,math
KEY={'OAK':'LV','SD':'LAC','STL':'LA'}
key=lambda t:KEY.get(t,t)
def cdf(z):return .5*math.erfc(-z/math.sqrt(2))
def clip(v,n):return max(-n,min(n,v))
games=sorted(csv.DictReader(open('games.csv')),key=lambda r:(r['gameday'],r['gametime'],r['game_id']))
for g in games:
    g['y']=int(g['season']);g['h'],g['a']=key(g['home_team']),key(g['away_team'])
    g['m']=int(g['home_score'])-int(g['away_score']) if g['home_score'] else None

def baseline():
    """Expected home margins from the app's All history model."""
    ratings={};base=21.5;year=0;day='';out=[]
    for g in games:
        if year!=g['y']:ratings={k:(a*.62,d*.62) for k,(a,d) in ratings.items()};year=g['y']
        if day!=g['gameday']:day=g['gameday'];frozen,level=dict(ratings),base
        x,y=frozen.get(g['h'],(0,0)),frozen.get(g['a'],(0,0))
        edge=0 if g['location']=='Neutral' else .95
        hs,as_=level+x[0]-y[1]+edge,level+y[0]-x[1]-edge
        out.append(hs-as_)
        if g['m'] is not None:
            e,f=clip(int(g['home_score'])-hs,22),clip(int(g['away_score'])-as_,22)
            ratings[g['h']]=(x[0]+.084*e,x[1]-.061*f);ratings[g['a']]=(y[0]+.084*f,y[1]-.061*e)
            base+=.006*((int(g['home_score'])+int(g['away_score']))/2-base)
    return out
def starters(prior,rookie):
    """Home minus away: each starter's value less the average value of his team's last 10 starters."""
    total,recent,pending,day,out={},{},[],'',[]
    def value(q):
        s,n=total.get(q,(0,0));return (s+prior*rookie)/(n+prior)
    for g in games:
        if day!=g['gameday']:
            day=g['gameday']
            for q,t,m in pending:
                s,n=total.get(q,(0,0));total[q]=(s*.97+m,n*.97+1);recent[t]=(recent.get(t,[])+[q])[-10:]
            pending=[]
        def edge(t,q):
            last=recent.get(t)
            return value(q)-sum(map(value,last))/len(last) if q and last else 0
        out.append(edge(g['h'],g['home_qb_id'])-edge(g['a'],g['away_qb_id']))
        if g['m'] is not None:
            for q,t,m in [(g['home_qb_id'],g['h'],g['m']),(g['away_qb_id'],g['a'],-g['m'])]:
                if q:pending.append((q,t,clip(m,28)))
    return out
def grade(pred,lo,hi):
    rows=[(p,g['m']) for p,g in zip(pred,games) if lo<=g['y']<=hi and g['m'] and int(g['week'])<=(18 if g['y']>=2021 else 17)]
    return sum((p>0)==(m>0) for p,m in rows),len(rows),round(sum((cdf(p/13.5)-(m>0))**2 for p,m in rows)/len(rows),5)
base=baseline()
print('settings | weight | fit 2006-22 | 2023-25 | 2026   (correct, games, Brier)')
print('baseline | - |',*[grade(base,*y) for y in [(2006,2022),(2023,2025),(2026,2026)]])
for prior in (10,20,40):
    for rookie in (-4,-6,-8):
        x=starters(prior,rookie)
        train=[(v,g['m']-b) for v,g,b in zip(x,games,base) if g['m'] is not None and 2006<=g['y']<=2022]
        w=sum(a*b for a,b in train)/sum(a*a for a,b in train)
        pred=[b+w*v for b,v in zip(base,x)]
        print(f'prior {prior} rookie {rookie} | {w:.4f} |',*[grade(pred,*y) for y in [(2006,2022),(2023,2025),(2026,2026)]],'<- app' if (prior,rookie)==(20,-6) else '')
