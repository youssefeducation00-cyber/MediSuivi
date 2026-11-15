import 'package:flutter/material.dart';

import 'screen_spec.dart';
import 'spec_helpers.dart';

final stateSpecs = <ScreenSpec>[
  ScreenSpec(
    figmaName: 'S01 • Première utilisation — modern',
    route: '/state/first-use',
    title: 'Créez votre première mesure',
    subtitle: 'Votre dossier est créé. Ajoutez votre première mesure pour lancer votre suivi et commencer à suivre vos données.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.add_rounded),
      info(
        'Autres actions possibles :',
        '• configurer un rappel\n• ajouter un document médical',
      ),
      button('Ajouter ma première mesure', route: '/patient/add-measure'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S02 • Hors ligne — modern',
    route: '/state/offline',
    title: 'Mesure enregistrée localement',
    subtitle: 'La mesure est sauvegardée sur cet appareil. La synchronisation avec un serveur n’est pas encore disponible.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.sync_rounded),
      info(
        'Synchronisation en attente',
        '1 mesure en attente de synchronisation\nDernière tentative · 14:32',
      ),
      button('Réessayer la synchronisation'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S03 • Erreur de saisie — modern',
    route: '/state/input-error',
    title: 'Vérifiez la valeur saisie',
    subtitle: 'La valeur saisie ne peut pas être enregistrée. Vérifiez le format, corrigez le champ puis réessayez.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.error_outline_rounded),
      info(
        'Erreur de saisie',
        'Glycémie : abc g/L\nEntrez une valeur numérique et vérifiez l’unité.',
      ),
      button('Corriger la mesure', route: '/patient/add-measure'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S04 • Précision demandée — modern',
    route: '/state/clarification',
    title: 'Une précision est nécessaire',
    subtitle: 'Le modérateur a besoin d’une information supplémentaire avant d’affecter votre demande à un spécialiste.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.question_mark_rounded),
      info(
        'Question du modérateur',
        'À quels moments les mesures ont-elles été prises par rapport aux repas ?',
      ),
      button('Répondre à la demande', route: '/patient/ask'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S05 • Demande rejetée — modern',
    route: '/state/rejected',
    title: 'Demande non transmise',
    subtitle: 'Votre demande a été rejetée avec un motif. Vous pouvez la reformuler et l’envoyer à nouveau.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.close_rounded),
      info(
        'Motif',
        'La demande porte sur une modification de traitement, hors du périmètre de la messagerie.',
      ),
      button('Reformuler ma question', route: '/patient/ask'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S06 • IA indisponible — modern',
    route: '/state/ai-offline',
    title: 'L’IA est temporairement indisponible',
    subtitle: 'La réponse médicale reste possible : le médecin peut rédiger directement sans utiliser le module IA.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.auto_awesome_outlined),
      info(
        'Service médical disponible',
        'Aucune demande n’est bloquée par cette panne.',
      ),
      button('Continuer sans IA', route: '/doctor/reply'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S07 • Échec d’import du document — modern',
    route: '/state/import-failed',
    title: 'L’import du document a échoué',
    subtitle: 'Le fichier n’a pas été ajouté au dossier. Vérifiez votre connexion Internet, puis réessayez l’importation.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.error_outline_rounded),
      info(
        'Vérifiez :',
        '• que le fichier est lisible\n• que le format est PDF ou image',
      ),
      button('Réessayer l’import', route: '/patient/add-document'),
    ],
  ),
  ScreenSpec(
    figmaName: 'S08 • Session expirée — modern',
    route: '/state/session-expired',
    title: 'Votre session a expiré',
    subtitle: 'Pour protéger vos données de santé, la session a expiré après une période d’inactivité. Vos modifications sont conservées.',
    centered: true,
    showBack: false,
    blocks: [
      state(Icons.lock_outline_rounded),
      info(
        'Sécurité de la session',
        'Une nouvelle authentification est nécessaire pour reprendre votre activité.',
      ),
      button('Me reconnecter', route: '/patient-login'),
    ],
  ),
];
