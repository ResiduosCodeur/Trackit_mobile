bool trusted(Uri site, Uri? link) =>
    link != null &&
    (link.scheme == 'https' ||
        (link.scheme == 'http' &&
            site.scheme == 'http' &&
            site.host == '127.0.0.1')) &&
    link.host.isNotEmpty &&
    link.userInfo.isEmpty &&
    link.origin == site.origin;

bool canImport(Uri site, Uri? link) =>
    link != null &&
    trusted(site, link) &&
    (link.path.startsWith('/join/') || link.path == '/reset-password');
