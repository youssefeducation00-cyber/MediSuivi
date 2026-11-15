import 'package:flutter/material.dart';

import 'screen_spec.dart';
import 'spec_helpers.dart';

final doctorSpecs = <ScreenSpec>[
  ScreenSpec(
    figmaName: 'D01 • Mes demandes — modern',
    route: '/doctor/requests',
    title: 'Espace médecin',
    subtitle: 'Dr A. El Mansouri · Compte vérifié',
    showBack: false,
    navKind: NavKind.doctor,
    navIndex: 0,
    blocks: [
      info(
        'Compte professionnel vérifié',
        'Accès uniquement aux demandes attribuées.',
        icon: Icons.verified_user_outlined,
      ),
      stats([
        item('À examiner', value: '4'),
        item('À valider', value: '2'),
        item('Répondues', value: '8'),
      ]),
      cardList([
        item(
          'Nouvelles mesures',
          subtitle: 'Q-1842',
          badge: 'À examiner',
          route: '/doctor/request',
        ),
        item(
          'Mesures du soir',
          subtitle: 'Q-1830',
          badge: 'À valider',
          route: '/doctor/validation',
        ),
        item('Suivi après crise', subtitle: 'Q-1819', badge: 'Répondue'),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: 'D02 • Demande attribuée — modern',
    route: '/doctor/request',
    title: 'Demande Q-1842',
    subtitle: 'Diabète · attribuée aujourd’hui',
    navKind: NavKind.doctor,
    navIndex: 0,
    blocks: [
      cardList([
        item(
          'Youssef Issam',
          subtitle: 'Consentement actif',
          badge: 'Dossier autorisé',
          icon: Icons.person_outline_rounded,
        ),
      ]),
      cardList([
        item(
          'Question',
          subtitle: 'Ma glycémie est plus élevée depuis deux jours. Dois-je transmettre d’autres informations ?',
          badge: '3 mesures · 1 analyse',
        ),
      ]),
      button('Voir le contexte autorisé', route: '/doctor/context'),
      button('Répondre directement', route: '/doctor/reply'),
      button('Utiliser un brouillon IA', route: '/doctor/ai-draft'),
    ],
  ),
  ScreenSpec(
    figmaName: 'D03 • Contexte médical autorisé — modern',
    route: '/doctor/context',
    title: 'Contexte médical autorisé',
    subtitle: 'Q-1842 · uniquement les données nécessaires',
    navKind: NavKind.doctor,
    navIndex: 1,
    blocks: [
      info(
        'Consentement actif pour cette demande',
        'Le reste du dossier reste masqué.',
        icon: Icons.privacy_tip_outlined,
      ),
      section('Contextes partagés'),
      cardList([
        item('Pathologie', value: 'Diabète type 2', badge: 'Vérifié'),
        item(
          'Traitement déclaré',
          value: 'Metformine · 500 mg',
          badge: 'Déclaré',
        ),
        item('Mesures jointes', value: '3 valeurs récentes', badge: 'Patient'),
        item('Document joint', value: 'Analyse · 02/10/2026', badge: 'Patient'),
      ]),
      info(
        'Principe de minimisation',
        'N’ouvrez que ce qui est utile à cette demande.',
        icon: Icons.visibility_outlined,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: 'D04 • Brouillon IA — modern',
    route: '/doctor/ai-draft',
    title: 'Brouillon IA',
    subtitle: 'Facultatif · invisible au patient',
    navKind: NavKind.doctor,
    navIndex: 0,
    blocks: [
      info(
        'Le patient ne voit pas ce brouillon.',
        'Il doit être corrigé ou rejeté avant validation.',
        icon: Icons.visibility_off_outlined,
      ),
      info(
        'Sources utilisées',
        'Référentiel médical interne validé\nContexte patient autorisé',
        icon: Icons.source_outlined,
      ),
      field(
        'Proposition',
        value: 'Les mesures récentes diffèrent de l’historique saisi. Le contexte des repas peut contribuer à cette variation. Vérifier les seuils personnalisés déjà définis avec le patient.',
      ),
      info(
        'Incertitude signalée',
        'L’explication par les repas nécessite votre appréciation.',
        icon: Icons.warning_amber_rounded,
      ),
      button('Corriger', route: '/doctor/validation'),
      button('Rejeter'),
    ],
  ),
  ScreenSpec(
    figmaName: 'D05 • Réponse directe — modern',
    route: '/doctor/reply',
    title: 'Rédiger une réponse',
    subtitle: 'Sans utiliser l’IA',
    navKind: NavKind.doctor,
    navIndex: 0,
    blocks: [
      info(
        'Mode réponse directe',
        'Le service reste disponible même si l’IA est indisponible.',
        icon: Icons.edit_note_rounded,
      ),
      field(
        'Réponse médicale',
        value: 'Vos mesures récentes diffèrent de votre moyenne habituelle. Continuez le plan de suivi déjà défini et notez le contexte des repas. Si de nouveaux symptômes apparaissent, contactez votre équipe de soins.',
      ),
      info(
        'Outils',
        'Joindre une consigne validée\nAjouter une référence au dossier',
        icon: Icons.attach_file_rounded,
      ),
      button('Préparer la validation', route: '/doctor/validation'),
    ],
  ),
  ScreenSpec(
    figmaName: 'D06 • Validation finale — modern',
    route: '/doctor/validation',
    title: 'Validation finale',
    subtitle: 'Q-1842',
    navKind: NavKind.doctor,
    navIndex: 0,
    blocks: [
      info(
        'Vous validez cette version exacte.',
        'Toute modification ultérieure annulera cette validation.',
        icon: Icons.verified_outlined,
      ),
      cardList([
        item(
          'Réponse au patient',
          subtitle: 'Vos mesures récentes diffèrent de votre moyenne habituelle. Continuez le plan de suivi déjà défini et notez le contexte des repas. Si de nouveaux symptômes apparaissent, contactez votre équipe de soins.',
          badge: 'Version finale',
        ),
      ]),
      info(
        'Traduction arabe',
        'Une traduction peut être proposée par l’IA, mais elle doit être relue.',
        icon: Icons.translate_rounded,
      ),
      info(
        'Option FAQ',
        'Proposer une version anonymisée pour la FAQ. Publication après validation séparée.',
        icon: Icons.help_outline_rounded,
      ),
      button('Valider et envoyer', route: '/doctor/faq-validation'),
    ],
  ),
  ScreenSpec(
    figmaName: 'D07 • Validation FAQ — modern',
    route: '/doctor/faq-validation',
    title: 'Validation FAQ',
    subtitle: 'Contenu général · aucun dossier patient',
    navKind: NavKind.doctor,
    navIndex: 2,
    blocks: [
      info(
        'Contenu anonymisé et généralisé',
        'Vérifiez qu’aucune information personnelle ne reste.',
        icon: Icons.privacy_tip_outlined,
      ),
      field(
        'Question générale',
        value: 'Comment contextualiser correctement une mesure de glycémie ?',
      ),
      field(
        'Réponse',
        value: 'Le contexte d’une mesure, par exemple avant ou après un repas, aide à comprendre l’historique. Les modalités exactes de suivi restent celles définies avec le professionnel de santé.',
      ),
      pills('Métadonnées', ['Diabète', 'glycémie']),
      textBlock(subtitle: 'Révision prévue : 03/01/2027'),
      button('Valider et publier', route: '/doctor/requests'),
    ],
  ),
];
