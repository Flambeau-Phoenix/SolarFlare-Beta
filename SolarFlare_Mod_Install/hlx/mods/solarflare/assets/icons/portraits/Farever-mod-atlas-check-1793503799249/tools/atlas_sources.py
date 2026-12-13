"""Select the same current/legacy atlas family used by GameIcons."""
from pathlib import Path


def atlas_json_paths(icons: Path):
    modern = (icons / 'atlas1.json').is_file() and (icons / 'atlas1.png').is_file()
    stems = ('atlas3', 'atlas1', 'atlas2', 'atlas_consumables') if modern else ('atlas3', 'atlas', 'atlas2', 'atlas_consumables')
    return [icons / f'{stem}.json' for stem in stems
            if (icons / f'{stem}.json').is_file() and (icons / f'{stem}.png').is_file()]
