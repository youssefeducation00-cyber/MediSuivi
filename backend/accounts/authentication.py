from rest_framework.exceptions import AuthenticationFailed
from rest_framework_simplejwt.authentication import JWTAuthentication


def require_active(user):
    if user.deleted_at or not user.is_active or not user.email_verified:
        raise AuthenticationFailed('Compte inactif ou email non vérifié.')
    if user.role == 'specialist' and not user.professional_verified:
        raise AuthenticationFailed('Compte professionnel non vérifié.')


class ActiveJWTAuthentication(JWTAuthentication):
    def get_user(self, validated_token):
        user = super().get_user(validated_token)
        require_active(user)
        if user.role == 'moderator' and not validated_token.get('mfa'):
            raise AuthenticationFailed('Second facteur requis.')
        return user
