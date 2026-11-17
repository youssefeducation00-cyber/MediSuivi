"""Strict, reproducible import of relevant MedQuAD subsets, without publication."""
import hashlib
import re
import xml.etree.ElementTree as ET
from pathlib import PurePosixPath
from urllib.parse import urlsplit
from zipfile import ZipFile

REVISION = '577bd37b96c02d1833b2c9eed2de9f96964e96cb'
ARCHIVE_SHA256 = '161d948f8ce8f82accca1f5769a512dff2a01af2b3004d48f2b3da2758a38a09'
COLLECTIONS = {'4_MPlus_Health_Topics_QA', '5_NIDDK_QA', '8_NHLBI_QA_XML', '9_CDC_QA'}
HOSTS = {'www.nlm.nih.gov', 'medlineplus.gov', 'www.niddk.nih.gov',
         'www.nhlbi.nih.gov', 'www.cdc.gov'}
ATTRIBUTION = ('MedQuAD — Asma Ben Abacha and Dina Demner-Fushman. '
               'A Question-Entailment Approach to Question Answering (2019). '
               'CC BY 4.0: https://creativecommons.org/licenses/by/4.0/. '
               'Original English text; not clinically revalidated by MediSuivi. '
               'MedlinePlus excerpts: Source: MedlinePlus, National Library of Medicine.')


def disease_code(focus):
    """Classify the subject, never incidental words within a long answer."""
    text = focus.casefold()
    if any(term in text for term in ('insipidus', 'pulmonary hypertension', 'low blood pressure',
                                    'financial help', 'american indians')):
        return None
    if re.search(r'\basthma\b', text):
        return 'asthma'
    if re.search(r'\b(diabetes|diabetic|prediabetes)\b', text):
        return 'diabetes'
    if re.search(r'\b(hypertension|high blood pressure|blood pressure medicines)\b', text):
        return 'hypertension'
    return None


def records_from_zip(path, revision=REVISION):
    with ZipFile(path) as archive:
        for member in sorted(archive.infolist(), key=lambda m: m.filename):
            parts = PurePosixPath(member.filename).parts
            if len(parts) != 3 or parts[1] not in COLLECTIONS or not parts[2].endswith('.xml'):
                continue
            if member.file_size > 2_000_000:
                raise ValueError('Oversized XML document')
            raw = archive.read(member)
            if b'<!DOCTYPE' in raw.upper() or b'<!ENTITY' in raw.upper():
                raise ValueError('XML entities are not allowed')
            root = ET.fromstring(raw)
            focus = (root.findtext('Focus') or '').strip()
            code = disease_code(focus)
            if not code:
                continue
            source_url = root.get('url', '')
            url = urlsplit(source_url)
            if url.scheme not in ('http', 'https') or url.hostname not in HOSTS or url.username:
                raise ValueError('Unrecognized institution source URL')
            for pair in root.findall('./QAPairs/QAPair'):
                q = pair.find('Question')
                a = pair.find('Answer')
                question = ''.join(q.itertext()).strip() if q is not None else ''
                answer = ''.join(a.itertext()).strip() if a is not None else ''
                if not question or not answer:
                    continue
                source_file = '/'.join(parts[1:])
                external_id = f'{source_file}:{q.get("qid") or pair.get("pid")}'
                digest = hashlib.sha256(f'{question}\n{answer}'.encode()).hexdigest()
                yield code, dict(external_id=external_id, focus=focus, question=question,
                    answer=answer, question_type=q.get('qtype', ''), source_name=root.get('source', ''),
                    source_url=source_url, dataset_revision=revision, source_file=source_file,
                    attribution=ATTRIBUTION, content_sha256=digest)
