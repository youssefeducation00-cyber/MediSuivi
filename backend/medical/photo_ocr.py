import base64
import binascii

from django.core.files.uploadedfile import SimpleUploadedFile
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.parsers import JSONParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.permissions import IsPatient
from questions import ai_assistance
from .serializers import DocumentSerializer


MAX_IMAGE_BYTES = 10 * 1024 * 1024


class PhotoOCRInput(serializers.Serializer):
    image_base64 = serializers.CharField(max_length=4 * ((MAX_IMAGE_BYTES + 2) // 3))
    language = serializers.ChoiceField(choices=('fr', 'ar'))
    consent = serializers.BooleanField()

    def validate_consent(self, value):
        if not value:
            raise serializers.ValidationError('Confirmez l’envoi de cette photo à Gemini.')
        return value


class PhotoOCROutput(serializers.Serializer):
    extraction = serializers.CharField(allow_blank=True)
    translation = serializers.CharField(allow_blank=True)


class PhotoOCRView(APIView):
    permission_classes = [IsPatient]
    parser_classes = [JSONParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'ai'

    @extend_schema(request=PhotoOCRInput, responses=PhotoOCROutput)
    def post(self, request):
        if not ai_assistance.photo_available():
            raise ai_assistance.AIUnavailable('Lecture de photo par Gemini indisponible.')
        serializer = PhotoOCRInput(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        try:
            image = base64.b64decode(values['image_base64'], validate=True)
        except (binascii.Error, ValueError):
            raise serializers.ValidationError({'image_base64': 'Photo illisible.'}) from None
        if len(image) > MAX_IMAGE_BYTES:
            raise serializers.ValidationError({'image_base64': 'Photo limitée à 10 Mo.'})
        if image.startswith(b'\x89PNG\r\n\x1a\n'):
            extension, mime_type = 'png', 'image/png'
        elif image.startswith(b'\xff\xd8\xff'):
            extension, mime_type = 'jpg', 'image/jpeg'
        else:
            raise serializers.ValidationError({'image_base64': 'Photo JPEG ou PNG requise.'})
        DocumentSerializer().validate_file(SimpleUploadedFile(f'photo.{extension}', image))
        result = ai_assistance.read_photo(image, mime_type, values['language'])
        return Response(result, headers={'Cache-Control': 'no-store'})
