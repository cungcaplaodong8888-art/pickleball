import os
import io

files_to_edit = [
    r'lib\ui\owner\owner_dashboard_screen.dart',
    r'lib\ui\matches\match_result_detail_screen.dart',
    r'lib\ui\map\court_detail_screen.dart',
    r'lib\ui\matches\opponent_analysis_screen.dart',
    r'lib\ui\community\elo_history_screen.dart',
    r'lib\ui\community\player_profile_screen.dart',
    r'lib\logic\match_provider.dart',
    r'lib\data\models\match_model.dart',
]

cwd = r'c:\Users\Admin\Desktop\pickleball_app_fixed\pickleball_app_v21_polished\pickleball_app'

for f in files_to_edit:
    fpath = os.path.join(cwd, f)
    if os.path.exists(fpath):
        with io.open(fpath, 'r', encoding='utf-8') as file:
            content = file.read()
            
        content = content.replace("'player_id'", "'user_id'")
        content = content.replace("match_players(player_id)", "match_players(user_id)")
        content = content.replace("'player_id, team'", "'user_id, team'")
        content = content.replace("'player_id, joined_at'", "'user_id, joined_at'")
        
        with io.open(fpath, 'w', encoding='utf-8') as file:
            file.write(content)
print('Done replacing player_id -> user_id')
