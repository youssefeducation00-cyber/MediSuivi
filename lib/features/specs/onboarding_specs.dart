import 'package:flutter/material.dart';

import 'screen_spec.dart';
import 'spec_helpers.dart';
import '../../core/auth_service.dart';

final onboardingSpecs = <ScreenSpec>[
  ScreenSpec(
    figmaName: '01 • Choisir mon espace — modern',
    route: '/role',
    title: 'Bienvenue',
    subtitle: 'Choisissez votre espace pour continuer.',
    showBack: false,
    centered: true,
    blocks: [
      choices([
        item(
          'Je suis patient',
          subtitle: 'Suivre mes maladies, mes mesures et mes questions.',
          route: '/patient-login',
          icon: Icons.favorite_border_rounded,
        ),
        item(
          'Je suis professionnel',
          subtitle: 'Médecin ou modérateur · accès sécurisé.',
          route: '/pro-login',
          icon: Icons.badge_outlined,
        ),
      ]),
    ],
  ),
  ScreenSpec(
    figmaName: '02 • Connexion patient — modern',
    route: '/patient-login',
    title: 'Connexion patient',
    subtitle: 'Accédez à votre suivi en toute sécurité.',
    blocks: [
      if (AuthService.demoMode)
        info('Mode démonstration', 'Accès libre sans identifiants ni code.'),
      if (AuthService.demoMode) ...[
        field('E-mail', hint: 'patient@exemple.test (facultatif)'),
        field(
          'Mot de passe',
          hint: 'Mot de passe fictif (facultatif)',
          obscure: true,
        ),
      ],
      if (!AuthService.demoMode) ...[
        field('E-mail', hint: 'nom@exemple.com'),
        field('Mot de passe', value: 'motdepasse', obscure: true),
        textBlock(subtitle: 'Mot de passe oublié ?'),
      ],
      button('Se connecter', route: '/patient/home'),
      if (!AuthService.demoMode) button('Vérifier mon email'),
      spacer(12),
      textBlock(title: 'Nouveau sur MediSuivi ?'),
      button('Créer un compte', route: '/patient-signup'),
      info(
        'Vos données de santé sont privées',
        'L’accès au dossier dépend de votre consentement et du rôle du professionnel.',
        icon: Icons.lock_outline_rounded,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: '03 • Créer un compte patient — modern',
    route: '/patient-signup',
    title: 'Créer mon compte patient',
    subtitle:
        'Une inscription rapide. Votre dossier médical sera créé ensuite.',
    blocks: [
      if (AuthService.demoMode)
        info(
          'Mode démonstration',
          'Accès libre : aucun email, mot de passe ou code requis.',
        ),
      if (AuthService.demoMode) ...[
        field('Nom complet'),
        field('E-mail', hint: 'patient@exemple.test'),
        field('Téléphone'),
        field('Adresse'),
        field(
          'Créer un mot de passe',
          hint: 'Mot de passe fictif',
          obscure: true,
        ),
      ],
      if (!AuthService.demoMode) ...[
        progress('Création du compte', 0.33),
        field('E-mail', hint: 'nom@exemple.com'),
        field('Créer un mot de passe', value: 'motdepasse', obscure: true),
        field('Confirmer le mot de passe', obscure: true),
        info(
          'Mot de passe sécurisé',
          '✓ 8 caractères minimum\n✓ au moins une lettre et un chiffre',
          icon: Icons.verified_user_outlined,
        ),
      ],
      button('Continuer', route: '/verify-account'),
    ],
  ),
  ScreenSpec(
    figmaName: '04 • Vérification du compte — modern',
    route: '/verify-account',
    title: 'Vérifiez votre compte',
    subtitle: 'Saisissez le code à six chiffres envoyé à votre e-mail. En développement local, il est affiché dans le terminal Django.',
    blocks: [
      progress('Vérification', 0.66),
      field('Code de vérification'),
      button('Renvoyer le code'),
      button('Vérifier', route: '/diseases'),
    ],
  ),
  ScreenSpec(
    figmaName: '05 • Mes maladies — modern',
    route: '/diseases',
    title: 'Mes maladies',
    subtitle: 'Sélectionnez une ou plusieurs pathologies.',
    blocks: [
      progress('Configuration du dossier', 0.2),
      cardList([
        item(
          'Diabète',
          subtitle: 'Suivi de la glycémie',
          badge: 'Sélectionné',
          icon: Icons.water_drop_outlined,
        ),
        item(
          'Hypertension',
          subtitle: 'Tension et fréquence cardiaque',
          badge: 'Sélectionné',
          icon: Icons.favorite_outline,
        ),
        item(
          'Asthme',
          subtitle: 'Symptômes, crises et débit si prescrit',
          icon: Icons.air_rounded,
        ),
      ]),
      button('Continuer', route: '/general-info'),
    ],
  ),
  ScreenSpec(
    figmaName: '06 • Informations générales — modern',
    route: '/general-info',
    title: 'Mon dossier médical',
    subtitle: 'Commençons par les informations générales.',
    blocks: [
      progress('Configuration du dossier', 0.4),
      field(
        'Nom complet',
        value: AuthService.demoMode ? 'Youssef Issam' : null,
      ),
      field(
        'Date de naissance',
        value: AuthService.demoMode ? '01 / 02 / 2007' : null,
      ),
      field('Sexe', value: AuthService.demoMode ? 'Masculin' : null),
      field('Taille (cm)'),
      field('Poids (kg)'),
      info('Informations facultatives', 'Groupe sanguin · Inconnu'),
      field('Groupe sanguin'),
      button('Continuer', route: '/history-allergies'),
    ],
  ),
  ScreenSpec(
    figmaName: '07 • Antécédents & allergies — modern',
    route: '/history-allergies',
    title: 'Antécédents et allergies',
    subtitle: 'Ajoutez les informations utiles à votre dossier.',
    blocks: [
      progress('Configuration du dossier', 0.55),
      section('Antécédents personnels et familiaux'),
      cardList([
        item(
          'Antécédents médicaux',
          subtitle: 'Aucun antécédent ajouté',
          badge: 'Ajouter',
        ),
        item(
          'Chirurgies / hospitalisations',
          subtitle: 'Aucun élément ajouté',
          badge: 'Ajouter',
        ),
        item(
          'Autres maladies',
          subtitle: 'Aucune autre maladie renseignée',
          badge: 'Ajouter',
        ),
        item(
          'Antécédents familiaux',
          subtitle:
              'Maladies ou chirurgies dans la famille et liens de parenté',
          badge: 'Ajouter',
        ),
      ]),
      section('Allergies déclarées'),
      cardList([
        item(
          'Allergies',
          subtitle: 'Aliments, environnement et médicaments',
          badge: 'Ajouter',
        ),
      ]),
      button('Continuer', route: '/treatments-setup'),
    ],
  ),
  ScreenSpec(
    figmaName: '08 • Traitements en cours — modern',
    route: '/treatments-setup',
    title: 'Mes traitements',
    subtitle:
        'Ajoutez uniquement les traitements déjà prescrits par votre médecin.',
    blocks: [
      progress('Configuration du dossier', 0.7),
      cardList([
        item(
          'Metformine',
          value: '500 mg · matin et soir',
          subtitle: 'Diabète',
          badge: 'Modifier',
          icon: Icons.medication_outlined,
        ),
      ]),
      button('＋ Ajouter un traitement'),
      info(
        'Scanner une ordonnance',
        'L’IA peut préremplir les médicaments, sous votre validation.',
        icon: Icons.document_scanner_outlined,
      ),
      info(
        'Sécurité',
        'MediSuivi ne modifie jamais une dose prescrite.',
        icon: Icons.health_and_safety_outlined,
      ),
      button('Continuer', route: '/tracking-settings'),
    ],
  ),
  ScreenSpec(
    figmaName: '09 • Paramètres de suivi — modern',
    route: '/tracking-settings',
    title: 'Configurer mes suivis',
    subtitle: 'Quelques informations propres à vos maladies.',
    blocks: [
      progress('Configuration du dossier', 0.82),
      info(
        'Mon suivi médical',
        'Recopiez uniquement les informations connues et les consignes prescrites. Vous pourrez compléter ces détails plus tard.',
      ),
      section('Diabète'),
      pills('Diabète · Type de diabète', [
        'Type 1',
        'Type 2',
        'Autre',
      ], primary: true),
      field('Précisez le type de diabète'),
      field('Diabète · Année du diagnostic'),
      field('Diabète · Médecin / établissement de suivi'),
      field('Diabète · Fréquence de suivi prescrite'),
      field('Diabète · Appareil de mesure / capteur'),
      field('Diabète · Fréquence et moments des mesures prescrits'),
      field(
        'Diabète · Objectifs prescrits et unités',
        hint: 'À recopier depuis votre ordonnance, si connus',
      ),
      field('Diabète · Symptômes / épisodes particuliers'),
      field('Diabète · Complications connues'),
      field('Diabète · Dernier contrôle / bilan'),
      field('Diabète · Consignes et précisions'),
      section('Hypertension'),
      field('Hypertension · Année du diagnostic'),
      field('Hypertension · Type / cause connue'),
      field('Hypertension · Médecin / établissement de suivi'),
      field('Hypertension · Fréquence de suivi prescrite'),
      field('Hypertension · Tensiomètre utilisé'),
      field('Hypertension · Fréquence et moments des mesures prescrits'),
      field(
        'Hypertension · Objectifs prescrits et unités',
        hint: 'À recopier depuis votre ordonnance, si connus',
      ),
      pills('Hypertension · Rappels de mesure', [
        'Activés',
        'Désactivés',
      ], primary: true),
      field('Hypertension · Symptômes / épisodes particuliers'),
      field('Hypertension · Complications connues'),
      field('Hypertension · Dernier contrôle / bilan'),
      field('Hypertension · Consignes et précisions'),
      section('Asthme'),
      field('Asthme · Année du diagnostic'),
      field('Asthme · Type / diagnostic précisé'),
      field('Asthme · Médecin / établissement de suivi'),
      field('Asthme · Fréquence de suivi prescrite'),
      field('Asthme · Déclencheurs connus'),
      field('Asthme · Symptômes et fréquence des crises'),
      field('Asthme · Dernière crise / hospitalisation'),
      field('Asthme · Inhalateur / dispositif utilisé'),
      field('Asthme · Débitmètre et valeurs de référence prescrites'),
      field('Asthme · Plan d’action prescrit'),
      field('Asthme · Dernier contrôle / bilan'),
      field('Asthme · Consignes et précisions'),
      button('Continuer', route: '/documents-onboarding'),
    ],
  ),
  ScreenSpec(
    figmaName: '10 • Documents médicaux — modern',
    route: '/documents-onboarding',
    title: 'Mes documents',
    subtitle: 'Ajoutez un document maintenant ou plus tard.',
    blocks: [
      progress('Configuration du dossier', 0.9),
      button('Photographier une ordonnance'),
      button('Scanner un bilan médical'),
      info(
        'Ordonnance, analyse ou compte rendu',
        'PDF ou photo',
        icon: Icons.upload_file_outlined,
      ),
      info(
        'Extraction assistée par IA',
        'L’extraction automatique n’est pas encore connectée. Votre photo est enregistrée uniquement après votre validation ; les traitements restent à saisir manuellement.',
        icon: Icons.auto_awesome_outlined,
      ),
      button('Ajouter un document', route: '/patient/add-document'),
      button('Je le ferai plus tard', route: '/consent'),
    ],
  ),
  ScreenSpec(
    figmaName: '11 • Consentement & confidentialité — modern',
    route: '/consent',
    title: 'Vos données, vos choix',
    subtitle: 'Vous gardez le contrôle sur le partage de votre dossier.',
    blocks: [
      info('Loi 09-08 et données personnelles', 'En connaître plus'),
      cardList([
        item(
          'Partage avec un spécialiste',
          subtitle: 'Autoriser le principe du partage lors d’une demande. Le spécialiste doit être affecté à votre demande ; il n’a pas accès à tout votre dossier. Le consentement est demandé à nouveau avant l’envoi.',
          badge: 'Actif',
          icon: Icons.share_outlined,
        ),
        item(
          'Documents médicaux',
          subtitle: 'Aucun document n’est partagé automatiquement. Vous choisissez les ordonnances, analyses ou comptes rendus utiles pour chaque demande. Prendre une photo ne vaut pas autorisation de la partager.',
          badge: 'Actif',
          icon: Icons.description_outlined,
        ),
        item(
          'Assistance IA',
          subtitle: 'Option facultative et indépendante. Lorsqu’un service IA est configuré, seule une traduction du texte anonymisé choisi par le médecin peut être proposée, avec un consentement distinct. Le médecin valide la version exacte avant toute réponse.',
          badge: 'Actif',
          icon: Icons.auto_awesome_outlined,
        ),
      ]),
      info(
        'Des choix indépendants et facultatifs',
        'Tous les choix sont désactivés par défaut. Vous pouvez terminer sans autoriser le partage ni l’IA. Ces préférences ne déclenchent aucun envoi.',
      ),
      info(
        'Stockage et contrôle',
        AuthService.demoMode
            ? 'Le dossier médical et les photos restent sur cet appareil pour le moment. La synchronisation médicale avec le serveur n’est pas active. L’accès à la caméra est demandé uniquement au moment de prendre une photo.'
            : 'Votre dossier, vos mesures, traitements, rappels et documents sont enregistrés dans votre compte. Seuls les éléments choisis sont joints à une demande. L’accès à la caméra est demandé au moment de prendre une photo.',
      ),
      info(
        'Modifier mes choix',
        'Vous pouvez revenir sur cette page avec la flèche de retour et modifier vos préférences. Pour une demande déjà partagée, utilisez la révocation du consentement dans le détail de la demande ; changer cette préférence ne révoque pas une demande existante.',
      ),
      button('Photographier une ordonnance'),
      button('Enregistrer mes choix et terminer', route: '/ready'),
    ],
  ),
  ScreenSpec(
    figmaName: '12 • Dossier prêt — modern',
    route: '/ready',
    title: 'Votre dossier est prêt',
    subtitle: 'Vous pouvez utiliser MediSuivi dès maintenant et compléter votre dossier à votre rythme.',
    centered: true,
    blocks: [
      state(Icons.check_rounded),
      if (AuthService.demoMode)
        progress('Dossier médical', 0.68, caption: '4 sections à compléter'),
      button('Accéder à MediSuivi', route: '/patient/home'),
    ],
  ),
  ScreenSpec(
    figmaName: '13 • Connexion professionnelle — modern',
    route: '/pro-login',
    title: 'Accès professionnel',
    subtitle: 'Médecin ou modérateur · votre rôle est reconnu automatiquement.',
    blocks: [
      if (AuthService.demoMode)
        info('Mode démonstration', 'Accès libre sans identifiants ni code.'),
      if (AuthService.demoMode) ...[
        field('E-mail', hint: 'professionnel@exemple.test (facultatif)'),
        field(
          'Mot de passe',
          hint: 'Mot de passe fictif (facultatif)',
          obscure: true,
        ),
      ],
      if (!AuthService.demoMode) ...[
        field('E-mail', hint: 'nom@exemple.com'),
        field('Mot de passe', value: 'motdepasse', obscure: true),
      ],
      button('Se connecter', route: '/doctor/requests'),
      if (!AuthService.demoMode) button('Vérifier mon email'),
      info(
        'Accès sécurisé',
        'Les droits sont appliqués selon le rôle et le statut du compte.',
        icon: Icons.security_outlined,
      ),
      button('Demander un accès', route: '/doctor-access-request'),
      if (AuthService.demoMode)
        button('Accès modérateur (démo)', route: '/moderator-2fa'),
    ],
  ),
  ScreenSpec(
    figmaName: '14 • Demander un accès médecin — modern',
    route: '/doctor-access-request',
    title: 'Demande d’accès',
    subtitle: 'Un médecin doit être vérifié avant de recevoir ou valider des demandes.',
    blocks: [
      if (AuthService.demoMode)
        info(
          'Mode démonstration',
          'Accès libre : aucun email, mot de passe ou code requis.',
        ),
      if (!AuthService.demoMode) ...[
        field('Nom complet', value: 'Dr A. El Mansouri'),
        field('E-mail', hint: 'nom@exemple.com'),
        field('Créer un mot de passe', obscure: true),
        field('Spécialité', value: 'Endocrinologie'),
        field('Numéro professionnel', hint: 'À renseigner'),
        button('Ajouter un justificatif professionnel'),
      ],
      button('Envoyer la demande', route: '/professional-verification'),
      textBlock(subtitle: 'Votre compte restera inactif jusqu’à validation.'),
    ],
  ),
  ScreenSpec(
    figmaName: '15 • Vérification professionnelle — modern',
    route: '/professional-verification',
    title: 'Vérification professionnelle',
    subtitle: 'Votre email est vérifié. Un administrateur doit contrôler puis activer votre accès professionnel.',
    centered: true,
    blocks: [
      state(Icons.schedule_rounded),
      cardList([
        item('1 · E-mail vérifié', subtitle: '✓'),
        item('2 · Vérification professionnelle', subtitle: 'En cours'),
        item('3 · Activation des droits', subtitle: 'À venir'),
      ]),
      button('Retour à la connexion', route: '/pro-login'),
    ],
  ),
  ScreenSpec(
    figmaName: '16 • Sécurité modérateur — modern',
    route: '/moderator-2fa',
    title: 'Vérification en deux étapes',
    subtitle: 'Un code supplémentaire protège l’espace de modération.',
    blocks: [
      info(
        'Code à usage unique',
        'Envoyé au canal de sécurité enregistré pour ce compte.',
        icon: Icons.shield_outlined,
      ),
      field('Code de sécurité'),
      button('Vérifier et accéder', route: '/moderator/queue'),
      info(
        'Session sensible',
        'Les actions de modération seront tracées et liées à votre identifiant.',
        icon: Icons.history_rounded,
      ),
    ],
  ),
  ScreenSpec(
    figmaName: 'Récupération du compte',
    route: '/password-reset',
    title: 'Mot de passe oublié',
    subtitle: 'Demandez un code puis choisissez un nouveau mot de passe.',
    blocks: [
      field('E-mail'),
      button('Envoyer le code'),
      field('Code de vérification'),
      field('Nouveau mot de passe', obscure: true),
      button('Modifier le mot de passe'),
    ],
  ),
];
