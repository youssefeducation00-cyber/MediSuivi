from django.contrib.auth.password_validation import validate_password
from django.db import transaction
from rest_framework import serializers
from .models import User


class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ['id', 'email', 'first_name', 'last_name', 'phone', 'language', 'role',
                  'email_verified', 'professional_verified', 'specialty', 'professional_number', 'available']
        read_only_fields = ['id', 'email', 'role', 'email_verified', 'professional_verified',
                            'specialty', 'professional_number', 'available']


class RegisterSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, trim_whitespace=False)

    class Meta:
        model = User
        fields = ['email', 'password', 'first_name', 'last_name', 'phone', 'language']

    def validate_email(self, value):
        value = value.lower()
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError('Adresse déjà utilisée.')
        return value

    def validate(self, attrs):
        validate_password(attrs['password'], User(email=attrs['email'], first_name=attrs.get('first_name', '')))
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        user = User.objects.create_user(**validated_data, is_active=False)
        from medical.models import PatientProfile
        PatientProfile.objects.create(user=user)
        return user


class ProfessionalRegisterSerializer(RegisterSerializer):
    specialty = serializers.CharField(max_length=120)
    professional_number = serializers.CharField(max_length=120)

    class Meta(RegisterSerializer.Meta):
        fields = RegisterSerializer.Meta.fields + ['specialty', 'professional_number']

    def create(self, validated_data):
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
