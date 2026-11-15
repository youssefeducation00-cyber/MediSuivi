import 'package:flutter/material.dart';

import 'screen_spec.dart';
import 'spec_helpers.dart';

final moderatorSpecs = <ScreenSpec>[
  ScreenSpec(
    figmaName: 'M01 • File de modération — modern',
    route: '/moderator/queue',
    title: 'Modération',
    subtitle: 'Bonjour · M-0184',
    showBack: false,
    navKind: NavKind.moderator,
    navIndex: 0,
    blocks: [
      info(
        'Vous orientez, vous ne diagnostiquez pas.',
        'Vue limitée aux informations nécessaires.',
        icon: Icons.shield_outlined,
      ),
      stats([
        item('À qualifier', value: '8'),
        item('À préciser', value: '3'),
        item('Affectées', value: '5'),
      ]),
      field('Recherche', hint: 'Rechercher une demande'),
      cardList([
        item(
          'Glycémie plus élevée',
          subtitle: 'Q-1842',
          badge: 'À qualifier',
          route: '/moderator/request',
        ),
        item(
          'Après activité physique',
          subtitle: 'Q-1838',
          badge: 'À préciser',
        ),
        item('Mesures du soir', subtitle: 'Q-1830', badge: 'Affectée'),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: 'M02 • Détail d’une demande — modern',
    route: '/moderator/request',
    title: 'Demande Q-1842',
    subtitle: 'Reçue hier · 18:12',
    navKind: NavKind.moderator,
    navIndex: 1,
    blocks: [
      info(
        'Vue minimisée',
        'Pas d’accès au dossier médical complet.',
        icon: Icons.visibility_off_outlined,
      ),
      cardList([
        item(
          'Question du patient',
          value: 'Glycémie plus élevée',
          subtitle: 'Ma glycémie est plus élevée depuis deux jours. Dois-je transmettre d’autres informations ?',
          badge: 'Diabète',
        ),
      ]),
      info(
        'Éléments joints',
        '3 mesures sélectionnées\n1 analyse sélectionnée',
        icon: Icons.attach_file_rounded,
      ),
      section('Choisir une action'),
      button('Demander précision', route: '/moderator/clarify'),
      button('Affecter', route: '/moderator/assign'),
      button('Rejeter', route: '/moderator/reject'),
      textBlock(subtitle: 'Toute action est horodatée.'),
    ],
  ),
  ScreenSpec(
    figmaName: 'M03 • Demander une précision — modern',
    route: '/moderator/clarify',
    title: 'Demander une précision',
    subtitle: 'Q-1842',
    navKind: NavKind.moderator,
    navIndex: 1,
    blocks: [
      info(
        'La demande reste ouverte.',
        'Le patient reçoit votre question et peut compléter son message.',
        icon: Icons.forum_outlined,
      ),
      field(
        'Précision demandée',
        value: 'Pouvez-vous préciser à quels moments les mesures ont été prises par rapport aux repas ?',
      ),
      pills('Suggestions', [
        'Préciser la date',
        'Préciser le contexte',
        'Ajouter un document',
      ]),
      button('Envoyer la demande de précision', route: '/moderator/queue'),
    ],
  ),
  ScreenSpec(
    figmaName: 'M04 • Affecter un spécialiste — modern',
    route: '/moderator/assign',
    title: 'Affecter un spécialiste',
    subtitle: 'Q-1842 · Diabète',
    navKind: NavKind.moderator,
    navIndex: 1,
    blocks: [
      info(
        'Comptes vérifiés uniquement',
        'Choix selon spécialité et disponibilité.',
        icon: Icons.verified_user_outlined,
      ),
      section('Spécialistes disponibles'),
      cardList([
        item(
          'Dr A. El Mansouri',
          subtitle: 'Endocrinologie · Disponible aujourd’hui',
          badge: 'Choisi',
          icon: Icons.person_outline_rounded,
        ),
        item(
          'Dr S. Amrani',
          subtitle: 'Médecine interne · Disponible demain',
          icon: Icons.person_outline_rounded,
        ),
        item(
          'Dr N. Idrissi',
          subtitle: 'Endocrinologie · Charge élevée',
          icon: Icons.person_outline_rounded,
        ),
      ]),
      button('Confirmer l’affectation', route: '/moderator/activity'),
    ],
  ),
  ScreenSpec(
    figmaName: 'M05 • Rejeter avec motif — modern',
    route: '/moderator/reject',
    title: 'Rejeter la demande',
    subtitle: 'Q-1842',
    navKind: NavKind.moderator,
    navIndex: 1,
    blocks: [
      info(
        'Le patient verra le motif.',
        'Il pourra reformuler et soumettre une nouvelle demande.',
        icon: Icons.warning_amber_rounded,
      ),
      pills('Motif', [
        'Hors périmètre',
        'Information insuffisante',
      ], primary: true),
      field(
        'Motif détaillé',
        value: 'Cette demande concerne une modification de traitement. MediSuivi ne permet pas au modérateur de donner ou valider ce type de recommandation.',
      ),
      info(
        'Alternative proposée au patient',
        'Reformuler la question ou contacter son équipe de soins si nécessaire.',
        icon: Icons.lightbulb_outline_rounded,
      ),
      button('Confirmer le rejet', route: '/moderator/activity'),
    ],
  ),
  ScreenSpec(
    figmaName: 'M06 • Journal de modération — modern',
    route: '/moderator/activity',
    title: 'Historique d’activité',
    subtitle: 'Actions sensibles et traçabilité',
    navKind: NavKind.moderator,
    navIndex: 3,
    blocks: [
      cardList([
        item(
          '14:32 · Q-1842',
          subtitle: 'Affectation · Dr A. El Mansouri',
          icon: Icons.circle,
        ),
        item(
          '13:46 · Q-1838',
          subtitle: 'Précision demandée',
          icon: Icons.circle,
        ),
        item('12:10 · Q-1827', subtitle: 'Rejet motivé', icon: Icons.circle),
        item(
          '10:22 · Q-1830',
          subtitle: 'Réaffectation · spécialiste',
          icon: Icons.circle,
        ),
      ]),
      info(
        'Session protégée par 2FA',
        'Les actions sont liées à votre identifiant modérateur.',
        icon: Icons.security_outlined,
      ),
    ],
  ),
];
