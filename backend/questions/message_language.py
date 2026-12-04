import logging
import re
import unicodedata
from collections import Counter
from functools import lru_cache
from pathlib import Path
from django.conf import settings

log = logging.getLogger(__name__)


def detect_language(text: str, fallback: str) -> str:
    arabic = latin = 0
    for char in text:
        if char.isalpha():
            name = unicodedata.name(char, '')
            arabic += 'ARABIC' in name
            latin += 'LATIN' in name
    return ('ar' if arabic > latin else 'fr') if arabic != latin else fallback


def _numbers(text: str) -> Counter[str]:
    normalized = ''.join(str(unicodedata.decimal(char)) if char.isdecimal() else char for char in text)
    normalized = normalized.replace(',', '.').replace('٫', '.').replace('−', '-')
    return Counter(sign + number for sign, number in re.findall(r'(?:([+-])\s*)?(\d+(?:\.\d+)?)', normalized))


def preserves_numbers(original: str, translation: str) -> bool:
    return _numbers(original) == _numbers(translation)


@lru_cache(maxsize=2)
def _model(source: str, target: str):
    import ctranslate2
    import sentencepiece
    folder = Path(settings.BASE_DIR) / '.local' / 'message-models' / f'{source}-{target}'
    return (ctranslate2.Translator(str(folder), device='cpu', compute_type='int8', intra_threads=2),
            sentencepiece.SentencePieceProcessor(model_file=str(folder / 'source.spm')),
            sentencepiece.SentencePieceProcessor(model_file=str(folder / 'target.spm')))


def translate_message(text: str, target: str) -> str:
    source = detect_language(text, target)
    if source == target:
        return ''
    try:
        model, encoder, decoder = _model(source, target)
        lines = []
        for line in text.splitlines():
            chunks = []
            for sentence in re.split(r'(?<=[.!?؟])\s+', line.strip()):
                tokens = encoder.encode(sentence, out_type=str)
                for offset in range(0, len(tokens), 220):
                    result = model.translate_batch([tokens[offset:offset + 220] + ['</s>']],
                                                   beam_size=3, max_decoding_length=512)[0]
                    output = result.hypotheses[0]
                    if not output or len(output) >= 511:
                        return ''
                    chunks.append(decoder.decode(output))
            lines.append(' '.join(chunks))
        translated = '\n'.join(lines).strip()
        if detect_language(translated, source) != target or not preserves_numbers(text, translated):
            return ''
        return translated
    except (ImportError, OSError, RuntimeError, ValueError):
        log.warning('Local message translation unavailable')
        return ''
