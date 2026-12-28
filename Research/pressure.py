"""Regenerate the compact team pass totals after plays.py."""
import csv,json
final={r['game_id'] for r in csv.DictReader(open('games.csv')) if r['home_score']}
out={}
for y in range(2022,2027):
    for k,x in json.load(open(f'work/invest/play_by_play_{y}.csv.gz.json')).items():
        if k.split('|')[0] in final and x.get('pass',0)>0:
            out[k]=[int(x['pass']),int(x.get('pressure',0)),round(x.get('pepa',0),8)]
json.dump(out,open('pressure.json','w'),separators=(',',':'),sort_keys=True)
print(len(out),set(k.split('|')[1] for k in out))
