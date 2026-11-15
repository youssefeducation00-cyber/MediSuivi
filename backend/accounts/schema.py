from drf_spectacular.contrib.rest_framework_simplejwt import SimpleJWTScheme


class ActiveJWTScheme(SimpleJWTScheme):
    target_class = 'accounts.authentication.ActiveJWTAuthentication'
