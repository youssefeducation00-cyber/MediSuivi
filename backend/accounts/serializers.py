from django.contrib.auth.password_validation import validate_password
from django.db import transaction
from django.utils import timezone

from rest_framework import serializers
from .models import User

PRIVACY_NOTICE_VERSION = "09-08-2026-11-17-v2"


class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ['id', 'email', 'first_name', 'last_name', 'phone', 'language', 'role',
                  'email_verified', 'professional_verified', 'specialty', 'professional_number', 'available', 'privacy_notice_version', 'privacy_notice_accepted_at']
        read_only_fields = ['id', 'email', 'role', 'email_verified', 'professional_verified',
                            'specialty', 'professional_number', 'available', 'privacy_notice_version', 'privacy_notice_accepted_at']


class RegisterSerializer(serializers.ModelSerializer):
    requires_privacy_acceptance = True
    privacy_notice_accepted = serializers.BooleanField(write_only=True, required=False)
    privacy_notice_version = serializers.CharField(max_length=40, write_only=True, required=False)
    password = serializers.CharField(write_only=True, trim_whitespace=False)

    class Meta:
        model = User
        fields = ['email', 'password', 'first_name', 'last_name', 'phone', 'language', 'privacy_notice_accepted', 'privacy_notice_version']

    def validate_email(self, value):
        value = value.lower()
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError('Adresse déjà utilisée.')
        return value

    def validate(self, attrs):
        if self.requires_privacy_acceptance:
            if attrs.get('privacy_notice_accepted') is not True:
                raise serializers.ValidationError({'privacy_notice_accepted': 'Votre accord explicite est requis.'})
            if attrs.get('privacy_notice_version') != PRIVACY_NOTICE_VERSION:
                raise serializers.ValidationError({'privacy_notice_version': 'Actualisez la notice avant de continuer.'})
        validate_password(attrs['password'], User(email=attrs['email'], first_name=attrs.get('first_name', '')))
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        validated_data.pop('privacy_notice_accepted')
        validated_data['privacy_notice_accepted_at'] = timezone.now()
        user = User.objects.create_user(**validated_data, is_active=False)
        from medical.models import PatientProfile
        PatientProfile.objects.create(user=user)
        return user


class ProfessionalRegisterSerializer(RegisterSerializer):
    requires_privacy_acceptance = False
    specialty = serializers.CharField(max_length=120)
    professional_number = serializers.CharField(max_length=120)

    class Meta(RegisterSerializer.Meta):
        fields = RegisterSerializer.Meta.fields + ['specialty', 'professional_number']

    def create(self, validated_data):
        validated_data.pop('privacy_notice_accepted', None)
        validated_data.pop('privacy_notice_version', None)
        return User.objects.create_user(**validated_data, role='specialist', is_active=False)


class LoginSerializer(serializers.Serializer):
    email = serializers.EmailField()
    password = serializers.CharField(trim_whitespace=False, write_only=True)


class EmailSerializer(serializers.Serializer):
    email = serializers.EmailField()


class ChallengeSerializer(serializers.Serializer):
    challenge_id = serializers.IntegerField(min_value=1)
    code = serializers.RegexField(r'^\d{6}$')


class ResetSerializer(ChallengeSerializer):
    password = serializers.CharField(trim_whitespace=False, write_only=True)


class TokensSerializer(serializers.Serializer):
    access = serializers.CharField(read_only=True)
    refresh = serializers.CharField(read_only=True)


class LogoutSerializer(serializers.Serializer):
    refresh = serializers.CharField()


class RegisterResultSerializer(serializers.Serializer):
    id = serializers.IntegerField(read_only=True)
    challenge_id = serializers.IntegerField(read_only=True)


class LoginResultSerializer(TokensSerializer):
    access = serializers.CharField(read_only=True, required=False)
    refresh = serializers.CharField(read_only=True, required=False)
    challenge_id = serializers.IntegerField(read_only=True, required=False)
    mfa_required = serializers.BooleanField(read_only=True, required=False)


class MessageSerializer(serializers.Serializer):
    detail = serializers.CharField(read_only=True)
    challenge_id = serializers.IntegerField(read_only=True, required=False)
