import 'package:flutter/material.dart';

import '../../core/auth_service.dart';

import 'screen_spec.dart';
import 'spec_helpers.dart';

final patientSpecs = <ScreenSpec>[
  ScreenSpec(
    figmaName: '17 • Accueil patient — modern',
    route: '/patient/home',
    title: 'Bonjour Youssef',
    subtitle: 'Samedi 3 octobre',
    showBack: false,
    navKind: NavKind.patient,
    navIndex: 0,
    blocks: [
      hero(
        '2 actions restantes',
        subtitle: 'Aujourd’hui',
        items: [
          item('Mesure de tension', value: '20:00'),
          item('Traitement prescrit', value: '21:00'),
        ],
      ),
      section('Mes suivis'),
      cardList([
        item(
          'Diabète',
          value: '1,08 g/L',
          subtitle: 'Dernière mesure · 08:30',
          route: '/patient/diabetes',
          icon: Icons.water_drop_outlined,
        ),
        item(
          'Hypertension',
          value: '124 / 81 mmHg',
          subtitle: 'Dernière mesure · hier',
          icon: Icons.favorite_outline,
        ),
        item(
          'Asthme',
          value: 'Aucune crise récente',
          subtitle: 'Dernier suivi · 2 oct.',
          icon: Icons.air_rounded,
        ),
      ]),
      progress('Dossier médical', 0.68),
      button('Mon profil', route: '/patient/profile'),
    ],
  ),
  ScreenSpec(
    figmaName: 'Profil utilisateur local',
    route: '/patient/profile',
    title: 'Mon profil',
    subtitle: AuthService.demoMode
        ? 'Informations conservées sur cet appareil uniquement.'
        : 'Informations enregistrées dans votre compte.',
    navKind: NavKind.patient,
    navIndex: 0,
    blocks: [
      field('Nom complet'),
      field('E-mail', hint: 'patient@exemple.test'),
      field('Téléphone'),
      field('Adresse'),
      field('Date de naissance'),
      field('Sexe'),
      field('Taille (cm)'),
      field('Poids (kg)'),
      info('Informations facultatives', 'À compléter maintenant ou plus tard.'),
      field('Groupe sanguin'),
      button('Enregistrer mon profil', route: '/patient/home'),
    ],
  ),
  ScreenSpec(
    figmaName: '18 • Suivi diabète — modern',
    route: '/patient/diabetes',
    title: 'Diabète',
    subtitle: 'Mesures et tendance',
    navKind: NavKind.patient,
    navIndex: 1,
    blocks: [
      cardList([
        item(
          'Dernière mesure',
          value: '1,08 g/L',
          subtitle: '03 oct. · 08:30 · à jeun',
          route: '/patient/add-measure',
          icon: Icons.add_rounded,
        ),
      ]),
      chart('Tendance 7 jours'),
      pills('Actions rapides', ['＋ Mesure', '↗ Historique', '◷ Rappels']),
      button('Ajouter une mesure', route: '/patient/add-measure'),
      button('Voir l’historique', route: '/patient/history'),
      button('Gérer les rappels', route: '/patient/reminders'),
    ],
  ),
  ScreenSpec(
    figmaName: '19 • Ajouter une mesure — modern',
    route: '/patient/add-measure',
    title: 'Nouvelle mesure',
    subtitle: 'Diabète',
    navKind: NavKind.patient,
    navIndex: 1,
    blocks: [
      field('Glycémie', value: '1,08 g/L'),
      pills('Contexte', [
        'À jeun',
        'Avant repas',
        'Après repas',
      ], primary: true),
      field('Date et heure', value: '03/10/2026 · 08:30'),
      field('Symptômes / note', value: 'Aucun symptôme particulier'),
      info(
        '✓ Format et unité vérifiés',
        'La valeur reste modifiable avant enregistrement.',
        icon: Icons.verified_outlined,
      ),
      button('Enregistrer', route: '/patient/diabetes'),
    ],
  ),
  ScreenSpec(
    figmaName: '20 • Historique des mesures — modern',
    route: '/patient/history',
    title: 'Historique',
    subtitle: 'Diabète · glycémie',
    navKind: NavKind.patient,
    navIndex: 1,
    blocks: [
      pills('Filtres', ['7 j', '30 j', '3 mois', 'Contexte'], primary: true),
      chart('Glycémie'),
      section('Mesures récentes'),
      cardList([
        item('03 oct.', value: '1,08 g/L', badge: 'À jeun'),
        item('02 oct.', value: '1,12 g/L', badge: 'Après repas'),
        item('01 oct.', value: '0,99 g/L', badge: 'À jeun'),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: '21 • Dossier médical — modern',
    route: '/patient/record',
    title: 'Mon dossier médical',
    subtitle: 'Votre santé, organisée et traçable',
    navKind: NavKind.patient,
    navIndex: 3,
    blocks: [
      progress(
        'Complétion du dossier',
        0.68,
        caption: '4 sections à compléter',
      ),
      section('Informations de santé'),
      cardList([
        item(
          'Pathologies',
          subtitle: '3 suivies',
          badge: 'Vérifié',
          icon: Icons.check_circle_outline,
        ),
        item(
          'Traitements',
          subtitle: '2 actifs',
          badge: 'Déclaré',
          route: '/patient/treatments',
          icon: Icons.medication_outlined,
        ),
        item(
          'Allergies',
          subtitle: 'Aucune connue',
          badge: 'Déclaré',
          icon: Icons.check_circle_outline,
        ),
        item(
          'Antécédents',
          subtitle: '2 éléments',
          badge: 'Déclaré',
          icon: Icons.history_edu_outlined,
        ),
        item(
          'Documents',
          subtitle: '4 fichiers',
          badge: 'Déclaré',
          route: '/patient/documents',
          icon: Icons.folder_copy_outlined,
        ),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: '22 • Traitements du dossier — modern',
    route: '/patient/treatments',
    title: 'Traitements en cours',
    subtitle: 'Informations déclarées par le patient.',
    navKind: NavKind.patient,
    navIndex: 3,
    blocks: [
      info(
        'Origine : déclaré par le patient',
        'Un professionnel peut confirmer cette information dans le cadre autorisé.',
        icon: Icons.info_outline,
      ),
      cardList([
        item(
          'Metformine',
          value: '500 mg · matin et soir',
          subtitle: 'Ordonnance · 12/09/2026',
          badge: 'Déclaré',
          icon: Icons.medication_outlined,
        ),
        item(
          'Traitement HTA',
          value: 'Dose selon ordonnance',
          subtitle: 'Document · 21/08/2026',
          badge: 'Déclaré',
          icon: Icons.medication_outlined,
        ),
      ]),
      button('Ajouter un traitement prescrit'),
    ],
  ),
  ScreenSpec(
    figmaName: '23 • Mes documents — modern',
    route: '/patient/documents',
    title: 'Mes documents',
    subtitle: 'Accédez à vos ordonnances, analyses et comptes rendus',
    navKind: NavKind.patient,
    navIndex: 3,
    blocks: [
      button('Ajouter un document', route: '/patient/add-document'),
      cardList([
        item(
          'Analyse biologique',
          subtitle: '02/10/2026 · 3 valeurs extraites',
          icon: Icons.description_outlined,
        ),
        item(
          'Ordonnance',
          subtitle: '12/09/2026 · 2 traitements associés',
          icon: Icons.description_outlined,
        ),
        item(
          'Compte rendu',
          subtitle: '21/08/2026 · PDF · 2 pages',
          icon: Icons.description_outlined,
        ),
        item(
          'Analyse biologique',
          subtitle: '04/07/2026 · Vérifiée manuellement',
          icon: Icons.description_outlined,
        ),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: '24 • Ajouter un document — modern',
    route: '/patient/add-document',
    title: 'Ajouter un document',
    subtitle: 'Choisissez une source',
    navKind: NavKind.patient,
    navIndex: 3,
    blocks: [
      cardList([
        item(
          'Scanner un bilan médical',
          subtitle: 'Photographiez un résultat d’analyse, notamment un bilan de suivi du diabète.',
          icon: Icons.document_scanner_outlined,
        ),
        item(
          'Scanner avec l’appareil photo',
          subtitle: 'Idéal pour une ordonnance ou un résultat papier.\nOuvrir l’appareil photo ›',
          route: '/patient/verify-extraction',
          icon: Icons.photo_camera_outlined,
        ),
        item(
          'Importer un PDF ou une photo',
          subtitle: 'Depuis votre téléphone ou votre espace de fichiers.\nChoisir un fichier ›',
          route: '/patient/verify-extraction',
          icon: Icons.upload_file_outlined,
        ),
      ]),
      info(
        'Photo et confidentialité',
        'Vérifiez la lisibilité de la photo. Vous choisissez les documents à joindre à chaque demande médicale.',
        icon: Icons.privacy_tip_outlined,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: '25 • Vérifier l’extraction IA — modern',
    route: '/patient/verify-extraction',
    title: 'Vérifier le document',
    subtitle: 'Analyse biologique · photo',
    navKind: NavKind.patient,
    navIndex: 3,
    blocks: [
      info(
        'Informations proposées par l’IA',
        'Vérifiez chaque champ avant d’enregistrer.',
        icon: Icons.auto_awesome_outlined,
      ),
      cardList([
        item(
          'Type de document',
          value: 'Analyse biologique',
          badge: '✓ Vérifié',
        ),
        item('Date', value: '02/10/2026', badge: '✓ Vérifié'),
        item('Laboratoire', value: 'Laboratoire Central', badge: '✓ Vérifié'),
        item('Glycémie', value: '1,08 g/L', badge: '✓ Vérifié'),
      ]),
      button('Confirmer et enregistrer', route: '/patient/documents'),
    ],
  ),
  ScreenSpec(
    figmaName: '26 • Rappels — modern',
    route: '/patient/reminders',
    title: 'Mes rappels',
    subtitle: 'Mesures et traitements prescrits',
    navKind: NavKind.patient,
    navIndex: 1,
    blocks: [
      hero(
        'Mesure de tension',
        subtitle: 'Prochain rappel',
        items: [item('Aujourd’hui', value: '20:00')],
      ),
      cardList([
        item('08:00', value: 'Glycémie à jeun', badge: 'Terminé'),
        item('13:00', value: 'Traitement prescrit', badge: 'Terminé'),
        item('20:00', value: 'Mesure de tension', badge: 'À venir'),
      ]),
      button('Ajouter un rappel'),
    ],
  ),
  ScreenSpec(
    figmaName: '27 • Poser une question — modern',
    route: '/patient/ask',
    title: 'Poser une question',
    subtitle: 'Message médical non urgent',
    navKind: NavKind.patient,
    navIndex: 2,
    blocks: [
      info(
        'Pas pour une urgence',
        'Une situation urgente ne doit pas attendre une réponse dans l’application.',
        icon: Icons.warning_amber_rounded,
      ),
      pills('Pathologie', ['Diabète', 'Hypertension', 'Asthme'], primary: true),
      field(
        'Votre question',
        value: 'Ma glycémie est plus élevée depuis deux jours. Dois-je transmettre des informations supplémentaires avant mon prochain rendez-vous ?',
      ),
      pills('Joindre à cette demande', ['3 mesures', '1 analyse']),
      info(
        'Consentement',
        '✓ Je partage ces éléments avec le spécialiste affecté.',
        icon: Icons.check_circle_outline,
      ),
      button('Enregistrer ma question', route: '/patient/request-status'),
    ],
  ),
  ScreenSpec(
    figmaName: '28 • Suivi de ma demande — modern',
    route: '/patient/request-status',
    title: 'Demande Q-1842',
    subtitle: 'Diabète · envoyée hier',
    navKind: NavKind.patient,
    navIndex: 2,
    blocks: [
      cardList([
        item(
          'Glycémie plus élevée depuis deux jours',
          badge: 'En validation médicale',
        ),
      ]),
      section('Progression'),
      cardList([
        item('✓ Soumise', subtitle: 'Hier · 18:12'),
        item('✓ Modérée', subtitle: 'Hier · 18:40'),
        item('✓ Affectée au spécialiste', subtitle: 'Hier · 19:02'),
        item('✓ En validation médicale', subtitle: 'Aujourd’hui · 10:15'),
        item('○ Répondue', subtitle: 'En attente'),
      ]),
      info(
        'Traçabilité',
        'Le brouillon IA reste invisible. Chaque changement de statut est horodaté.',
        icon: Icons.history_rounded,
      ),
      button(
        'Voir une réponse validée (démo)',
        route: '/patient/validated-answer',
      ),
    ],
  ),
  ScreenSpec(
    figmaName: '29 • Réponse validée — modern',
    route: '/patient/validated-answer',
    title: 'Réponse médicale',
    subtitle: 'Question Q-1842',
    navKind: NavKind.patient,
    navIndex: 2,
    blocks: [
      info(
        '✓ Validée par Dr A. El Mansouri',
        '03/10/2026 · 14:24',
        icon: Icons.verified_outlined,
      ),
      cardList([
        item(
          'Réponse',
          subtitle: 'Vos mesures récentes diffèrent de votre moyenne habituelle. Continuez à suivre le plan déjà défini avec votre médecin et notez le contexte des repas. Si de nouveaux symptômes apparaissent ou si une valeur dépasse un seuil personnel indiqué, contactez votre équipe de soins.',
          badge: 'Version validée',
        ),
      ]),
      info(
        'العربية disponible',
        'Traduction proposée puis validée avant affichage.',
        icon: Icons.translate_rounded,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: '30 • FAQ médicale — modern',
    route: '/patient/faq',
    title: 'FAQ médicale',
    subtitle: 'Informations générales validées',
    navKind: NavKind.patient,
    navIndex: 2,
    blocks: [
      field('Recherche', hint: 'Rechercher une question…'),
      pills('Filtres', ['Tout', 'Diabète', 'HTA', 'Asthme'], primary: true),
      cardList([
        item(
          'Comment contextualiser une glycémie ?',
          subtitle: 'Diabète · validée le 28 sept.',
          badge: 'Validée',
        ),
        item(
          'Comment préparer une mesure de tension ?',
          subtitle: 'Hypertension · version 2',
          badge: 'Validée',
        ),
        item(
          'Que noter après une crise d’asthme ?',
          subtitle: 'Asthme · information générale',
          badge: 'Validée',
        ),
      ]),
      info(
        'Information générale uniquement',
        'Pour une situation personnelle, posez une question.',
        icon: Icons.info_outline_rounded,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: '31 • Notifications — modern',
    route: '/patient/notifications',
    title: 'Notifications',
    subtitle: 'Contenu discret sur l’écran verrouillé',
    navKind: NavKind.patient,
    navIndex: 0,
    blocks: [
      info(
        'Aucune donnée de santé sensible dans le push',
        'Le détail apparaît seulement après ouverture sécurisée.',
        icon: Icons.notifications_none_rounded,
      ),
      cardList([
        item(
          'Une réponse médicale est disponible',
          subtitle: 'Aujourd’hui · 14:24',
          badge: 'Nouveau',
          icon: Icons.check_circle_outline,
        ),
        item(
          'Vous avez un rappel planifié',
          subtitle: 'Aujourd’hui · 08:00',
          badge: 'Info',
          icon: Icons.schedule_outlined,
        ),
        item(
          'Votre demande a été affectée',
          subtitle: 'Hier · 19:02',
          badge: 'Info',
          icon: Icons.share_outlined,
        ),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: '32 • Confidentialité & accès — modern',
    route: '/patient/privacy',
    title: 'Confidentialité',
    subtitle: 'Consentements et historique d’accès',
    navKind: NavKind.patient,
    navIndex: 3,
    blocks: [
      cardList([
        item(
          'Partage avec spécialiste affecté',
          subtitle: 'Actif pour les éléments sélectionnés',
          badge: 'Gérer',
          icon: Icons.share_outlined,
        ),
      ]),
      section('Derniers accès'),
      cardList([
        item(
          'Dr A. El Mansouri',
          subtitle: 'Dossier autorisé · Aujourd’hui · 10:12',
        ),
        item(
          'Modérateur M-0184',
          subtitle: 'Orientation de la demande · Hier · 18:36',
        ),
        item('Système', subtitle: '3 mesures jointes · Hier · 18:12'),
      ]),
      info(
        'Contrôles',
        'Révoquer un consentement\nGérer les appareils connectés\nParamètres de confidentialité',
        icon: Icons.security_outlined,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: '33 • العربية · الرئيسية — modern',
    route: '/patient/ar-home',
    title: 'مرحباً يوسف',
    subtitle: 'السبت 3 أكتوبر',
    showBack: false,
    rtl: true,
    navKind: NavKind.patient,
    navIndex: 0,
    blocks: [
      hero(
        'مهمتان للمتابعة',
        subtitle: 'اليوم',
        items: [
          item('قياس الضغط', value: '20:00'),
          item('العلاج الموصوف', value: '21:00'),
        ],
      ),
      section('متابعاتي'),
      cardList([
        item(
          'السكري',
          value: '1,08 g/L',
          subtitle: 'آخر قياس · 08:30',
          icon: Icons.water_drop_outlined,
        ),
        item(
          'ضغط الدم',
          value: '124 / 81',
          subtitle: 'آخر قياس · أمس',
          icon: Icons.favorite_outline,
        ),
        item(
          'الربو',
          value: 'لا توجد أزمة مسجلة',
          subtitle: 'آخر متابعة · 2 أكتوبر',
          icon: Icons.air_rounded,
        ),
      ]),
    ],
  ),
];
