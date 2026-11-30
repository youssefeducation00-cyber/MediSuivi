"""Install pinned French–Arabic OPUS-MT weights for local inference."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import urlopen
from shutil import copyfileobj

ROOT = Path(__file__).resolve().parents[1] / '.local' / 'message-models'
REVISIONS = {'fr-ar': '29b9e03ef025f3478205cf31e73a5651a3e3ade8',
             'ar-fr': '7ad2e4b788dbd55b8086cee8c010e9463562a724'}


def install(pair):
    folder = ROOT / pair
    folder.mkdir(parents=True, exist_ok=True)
    base = f'https://huggingface.co/gaudi/opus-mt-{pair}-ctranslate2/resolve/{REVISIONS[pair]}'
    for name in ('config.json', 'shared_vocabulary.json', 'source.spm', 'target.spm', 'model.bin'):
        dest = folder / name
        if dest.exists():
            continue
        with urlopen(f'{base}/{name}?download=true', timeout=120) as response, dest.with_suffix('.part').open('wb') as file:
            copyfileobj(response, file)
        dest.with_suffix('.part').replace(dest)


if __name__ == '__main__':
    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(install, REVISIONS))
