from django.utils.cache import patch_cache_control


def private_api_responses(get_response):
    """Keep credentials and patient data out of HTTP caches."""

    def middleware(request):
        response = get_response(request)
        if request.path_info.startswith('/api/v1/'):
            patch_cache_control(response, no_store=True, private=True)
        return response

    return middleware
