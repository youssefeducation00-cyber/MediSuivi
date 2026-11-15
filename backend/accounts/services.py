import secrets
from smtplib import SMTPException
from datetime import timedelta
from django.contrib.auth.hashers import make_password, check_password
from django.core.mail import send_mail
from django.utils import timezone
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework.exceptions import APIException
from .models import LoginChallenge, User


class EmailUnavailable(APIException):
    status_code = 503
    default_detail = 'Envoi du code indisponible. Réessayez plus tard.'


def issue_challenge(user, purpose):
    code = str(secrets.randbelow(1000000)).zfill(6)
    LoginChallenge.objects.filter(user=user, purpose=purpose, consumed=False).update(consumed=True)
    challenge = LoginChallenge.objects.create(user=user, purpose=purpose, code_hash=make_password(code),
                                               expires_at=timezone.now() + timedelta(minutes=10))
    try:
        send_mail('MediSuivi : code de sécurité', f'Votre code : {code}. Valable 10 minutes.', None, [user.email])
    except (SMTPException, OSError):
        raise EmailUnavailable() from None
    return challenge


def consume_challenge(challenge_id, code, purpose):
    # Caller holds an atomic transaction; invalid attempts must commit before raising.
    candidate = LoginChallenge.objects.filter(pk=challenge_id, purpose=purpose).values('user_id').first()
    if not candidate:
        return None
    # Issuance and consumption lock in the same user -> challenge order.
    user = User.objects.select_for_update().filter(pk=candidate['user_id']).first()
    if not user:
        return None
    challenge = LoginChallenge.objects.select_for_update().filter(pk=challenge_id, purpose=purpose).first()
    if not challenge or challenge.consumed or challenge.expires_at <= timezone.now() or challenge.attempts >= 5:
        return None
    challenge.attempts += 1
    valid = check_password(code, challenge.code_hash)
    challenge.consumed = valid or challenge.attempts >= 5
    challenge.save(update_fields=['attempts', 'consumed'])
    challenge.user = user
    return challenge if valid else None


def tokens(user, mfa=False):
    refresh = RefreshToken.for_user(user)
    refresh['mfa'] = mfa
    return {'refresh': str(refresh), 'access': str(refresh.access_token)}
