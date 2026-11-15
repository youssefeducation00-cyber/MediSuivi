from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction, IntegrityError
from rest_framework import generics, permissions, status
from rest_framework.response import Response
from rest_framework.exceptions import AuthenticationFailed, ValidationError
from rest_framework.throttling import ScopedRateThrottle
from rest_framework_simplejwt.views import TokenRefreshView
from rest_framework_simplejwt.serializers import TokenRefreshSerializer
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.exceptions import TokenError
from drf_spectacular.utils import extend_schema, extend_schema_view
from .models import User, LoginChallenge
from .serializers import (RegisterSerializer, ProfessionalRegisterSerializer, UserSerializer, LoginSerializer,
                          EmailSerializer, ChallengeSerializer, ResetSerializer, LogoutSerializer)
from .serializers import RegisterResultSerializer, LoginResultSerializer, MessageSerializer, TokensSerializer
from .services import issue_challenge, consume_challenge, tokens
from .authentication import require_active


class PublicView(generics.GenericAPIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'auth'


@extend_schema_view(post=extend_schema(responses={201: RegisterResultSerializer}))
class RegisterView(PublicView):
    serializer_class = RegisterSerializer

    @transaction.atomic
    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            with transaction.atomic():
                user = serializer.save()
        except IntegrityError:
            if User.objects.filter(email__iexact=serializer.validated_data['email']).exists():
                raise ValidationError({'email': 'Adresse déjà utilisée.'})
            raise
        challenge = issue_challenge(user, 'verify')
        return Response({'id': user.pk, 'challenge_id': challenge.pk}, status=status.HTTP_201_CREATED)


class ProfessionalRegisterView(RegisterView):
    serializer_class = ProfessionalRegisterSerializer


@extend_schema_view(post=extend_schema(responses=LoginResultSerializer))
class LoginView(PublicView):
    serializer_class = LoginSerializer

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = authenticate(request, email=serializer.validated_data['email'].lower(), password=serializer.validated_data['password'])
        if user is None:
            raise AuthenticationFailed('Identifiants invalides.')
        require_active(user)
        if user.role == 'moderator':
            with transaction.atomic():
                User.objects.select_for_update().get(pk=user.pk)
                challenge = issue_challenge(user, 'login')
            return Response({'challenge_id': challenge.pk, 'mfa_required': True})
        return Response(tokens(user))


@extend_schema_view(post=extend_schema(responses=MessageSerializer))
class VerifyView(PublicView):
    serializer_class = ChallengeSerializer
    purpose = 'verify'

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        with transaction.atomic():
            challenge = consume_challenge(**serializer.validated_data, purpose=self.purpose)
            if challenge and self.purpose == 'verify':
                user = challenge.user
                already_verified = user.email_verified
                user.email_verified = True
                if not already_verified:
                    user.is_active = user.role == 'patient'
                user.save(update_fields=['email_verified', 'is_active'])
        if not challenge:
            raise ValidationError('Code invalide, expiré ou déjà utilisé.')
        if self.purpose == 'login':
            require_active(challenge.user)
            if challenge.user.role != 'moderator':
                raise AuthenticationFailed('Compte invalide.')
            return Response(tokens(challenge.user, mfa=True))
        return Response({'detail': 'Email vérifié. Les professionnels doivent encore être activés par un administrateur.'})


@extend_schema_view(post=extend_schema(responses=TokensSerializer))
class MFAVerifyView(VerifyView):
    purpose = 'login'


@extend_schema_view(post=extend_schema(responses=MessageSerializer))
class RequestCodeView(PublicView):
    serializer_class = EmailSerializer
    purpose = 'verify'

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = User.objects.filter(email__iexact=serializer.validated_data['email']).first()
        result = {'detail': 'Si le compte est éligible, un code sera envoyé.'}
        if user and ((self.purpose == 'verify' and not user.email_verified) or self.purpose == 'reset'):
            with transaction.atomic():
                user = User.objects.select_for_update().get(pk=user.pk)
                if self.purpose == 'reset' or not user.email_verified:
                    result['challenge_id'] = issue_challenge(user, self.purpose).pk
        return Response(result)


class RequestResetView(RequestCodeView):
    purpose = 'reset'


@extend_schema_view(post=extend_schema(responses=MessageSerializer))
class ResetView(PublicView):
    serializer_class = ResetSerializer

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            validate_password(data['password'])
        except DjangoValidationError as exc:
            raise ValidationError({'password': exc.messages})
        with transaction.atomic():
            challenge = consume_challenge(data['challenge_id'], data['code'], 'reset')
            if challenge:
                try:
                    validate_password(data['password'], challenge.user)
                except DjangoValidationError as exc:
                    raise ValidationError({'password': exc.messages})
                challenge.user.set_password(data['password'])
                challenge.user.save(update_fields=['password'])
                LoginChallenge.objects.filter(user=challenge.user, consumed=False).update(consumed=True)
        if not challenge:
            raise ValidationError('Code invalide.')
        return Response({'detail': 'Mot de passe modifié.'})


class ActiveRefreshSerializer(TokenRefreshSerializer):
    @transaction.atomic
    def validate(self, attrs):
        token = RefreshToken(attrs['refresh'])
        from rest_framework_simplejwt.token_blacklist.models import OutstandingToken
        OutstandingToken.objects.select_for_update().filter(jti=token['jti']).first()
        # Recheck the blacklist after acquiring the lock: only one concurrent rotation succeeds.
        token = RefreshToken(attrs['refresh'])
        user = User.objects.filter(pk=token['user_id']).first()
        if not user:
            raise AuthenticationFailed('Compte invalide.')
        require_active(user)
        if user.role == 'moderator' and not token.get('mfa'):
            raise AuthenticationFailed('Second facteur requis.')
        if token.get('hash_password'):
            from rest_framework_simplejwt.utils import get_md5_hash_password
            if token['hash_password'] != get_md5_hash_password(user.password):
                raise AuthenticationFailed('Mot de passe modifié.')
        return super().validate(attrs)


class RefreshView(TokenRefreshView):
    serializer_class = ActiveRefreshSerializer
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'auth'


class MeView(generics.RetrieveUpdateAPIView):
    serializer_class = UserSerializer

    def get_object(self):
        return self.request.user


@extend_schema_view(post=extend_schema(responses={204: None}))
class LogoutView(generics.GenericAPIView):
    serializer_class = LogoutSerializer

    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            token = RefreshToken(serializer.validated_data['refresh'])
            if str(token['user_id']) != str(request.user.pk):
                raise ValidationError('Jeton non autorisé.')
            token.blacklist()
        except TokenError:
            raise ValidationError('Jeton invalide.')
        return Response(status=204)


class SpecialistListView(generics.ListAPIView):
    from .permissions import IsModerator
    permission_classes = [IsModerator]

    class DirectorySerializer(UserSerializer):
        class Meta(UserSerializer.Meta):
            fields = ['id', 'first_name', 'last_name', 'specialty', 'available']

    serializer_class = DirectorySerializer
    queryset = User.objects.filter(role='specialist', professional_verified=True, is_active=True, email_verified=True).order_by('pk')
