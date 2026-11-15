"""Opt-in fictional accounts and dataset for a local academic demonstration."""
import json
import os
import secrets
import uuid
from datetime import date, timedelta
from pathlib import Path
from django.conf import settings
from django.core.management import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone
from accounts.models import User
from medical.models import Disease, DossierCollection, PatientDisease, PatientProfile
from questions.models import Question, WorkflowEvent


class Command(BaseCommand):
    help = 'Créer un jeu de soutenance fictif, uniquement en DEBUG et sur confirmation explicite.'

    def add_arguments(self, parser):
        parser.add_argument('--confirm-local', action='store_true')
        parser.add_argument('--output', default=str(settings.BASE_DIR / '.local' / 'defense-demo-accounts.json'))

    @transaction.atomic
    def handle(self, *args, **options):
        if not settings.DEBUG or not options['confirm_local']:
            raise CommandError('Commande réservée au développement local : DEBUG=True et --confirm-local requis.')
        output = Path(options['output']).resolve()
        if output.exists():
            raise CommandError('Le fichier existe déjà. Aucun compte ni mot de passe remplacé.')
        roles = [('patient', 'patient'), ('moderator', 'moderator'), ('doctor', 'specialist'), ('doctor2', 'specialist')]
        emails = {name: f'{name}@demo.medisuivi.test' for name, _ in roles}
        if User.objects.filter(email__in=emails.values()).exists():
            raise CommandError('Des comptes de soutenance existent déjà. Aucun compte modifié.')
        credentials, users = {}, {}
        for name, role in roles:
            password = secrets.token_urlsafe(24) + 'Aa7!'
            users[name] = User.objects.create_user(emails[name], password, role=role, email_verified=True,
                is_active=True, professional_verified=role == 'specialist',
                first_name=name.capitalize(), last_name='FICTIF',
                specialty='Démonstration uniquement' if role == 'specialist' else '')
            credentials[name] = {'email': emails[name], 'password': password}
        patient = users['patient']
        now = timezone.now()
        PatientProfile.objects.create(user=patient, full_name='Patient fictif de soutenance', birth_date=date(1995, 5, 14),
            address='Adresse fictive', height_cm='175', weight_kg='70', dossier_revision=1)
        for disease in Disease.objects.filter(code__in=['diabetes', 'hypertension', 'asthma']):
            PatientDisease.objects.create(patient=patient, disease=disease)
        measures = []
        for day in range(7):
            for name, values in [
                ('Diabète', {'Glycémie': {'value': round(1.0 + (day % 3) * .1, 2), 'unit': 'g/L'}}),
                ('Hypertension', {'Systolique': {'value': 120 + day, 'unit': 'mmHg'}, 'Diastolique': {'value': 75 + day, 'unit': 'mmHg'}, 'Fréquence cardiaque': {'value': 70, 'unit': 'bpm'}}),
                ('Asthme', {'Crises': {'value': 0, 'unit': 'nombre'}, 'Prises du traitement': {'value': 0, 'unit': 'nombre'}}),
            ]:
                measures.append({'disease': name, 'date': (now - timedelta(days=day, hours=1)).isoformat(),
                    'values': values, 'context': 'À jeun' if name == 'Diabète' else 'Repos',
                    'symptoms': 'Données fictives de démonstration, sans interprétation clinique.', 'peakPrescribed': False})
        DossierCollection.objects.create(patient=patient, key='measures', records=measures)
        DossierCollection.objects.create(patient=patient, key='treatments', records=[{
            'id': str(uuid.uuid4()), 'title': 'Traitement fictif — ne pas utiliser', 'dosage': 'Voir ordonnance fictive', 'active': True}])
        DossierCollection.objects.create(patient=patient, key='reminders', records=[{
            'id': str(uuid.uuid4()), 'title': 'Mesure de démonstration', 'time': '08:00', 'recurrence': 'daily', 'enabled': True}])
        question = Question.objects.create(patient=patient, disease=Disease.objects.get(code='diabetes'),
            text='Question fictive : comment préparer mon carnet de mesures pour une consultation ?',
            consent=True, consent_at=now, shared_snapshot={'measures': [measures[0]], 'documents': []})
        WorkflowEvent.objects.create(question=question, actor=patient, action='submit', status='submitted')
        output.parent.mkdir(parents=True, exist_ok=True)
        descriptor = os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, 'w', encoding='utf-8') as stream:
            json.dump({'notice': 'Comptes et données fictifs ; usage local uniquement.', 'accounts': credentials}, stream, ensure_ascii=False, indent=2)
        self.stdout.write('Jeu fictif créé. Les identifiants sont dans le fichier demandé, jamais dans la sortie du terminal.')
