"""Reduce local nflverse play-by-play files to team-game totals. Python 3."""
import csv,gzip,glob,json,os,concurrent.futures
from collections import defaultdict
def reduce_file(path):
    out=path+'.json'
    if os.path.exists(out):return
    with gzip.open(path,'rt') as f:
        reader=csv.reader(f);header=next(reader)
        fields=[header.index(k) for k in 'game_id posteam play_type epa success down yardline_100 drive fixed_drive_result qb_hit sack game_half'.split()]
        games=defaultdict(lambda:defaultdict(float));drives=set()
        for row in reader:
            gid,t,play,e,s,down,yd,d,end,hit,sack,half=[row[i] for i in fields]
            if not t or e in ('','NA'):continue
            x=games[gid+'|'+t];epa=float(e)
            if play in ['field_goal','punt','kickoff','extra_point']:x['special']+=epa
            if down=='4' and play in ['run','pass','field_goal','punt']:
                x['fourth']+=1;x['go']+=play in ['run','pass']
            if play not in ['run','pass']:continue
            x['n']+=1;x['success']+=s=='1';x[play]+=1;x[play+'epa']+=epa
            x[half]+=1;x[half+'epa']+=epa
            if play=='pass' and (hit=='1' or sack=='1'):
                x['pressure']+=1;x['pepa']+=epa
            if yd.isdigit() and int(yd)<=20 and (gid,t,d) not in drives:
                drives.add((gid,t,d));x['rz']+=1;x['td']+=end=='Touchdown'
    json.dump(games,open(out,'w'))
with concurrent.futures.ThreadPoolExecutor(4) as ex:list(ex.map(reduce_file,glob.glob('work/invest/play_by_play*.csv.gz')))
