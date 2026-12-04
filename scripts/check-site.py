#!/usr/bin/env python3
"""Validate both locales, deployed paths and release links without dependencies."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit
import json
import struct
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / 'build' / 'site'
VERSION = (ROOT / 'VERSION').read_text().strip()
BASE_URL = 'https://oliver804.github.io/Local-Route-Launcher/'
LOCALES = {'zh-CN': BASE_URL, 'en': BASE_URL + 'en/', 'x-default': BASE_URL}
GUIDE_LOCALES = {'zh-CN': BASE_URL + 'gost/', 'en': BASE_URL + 'en/gost/', 'x-default': BASE_URL + 'gost/'}
ARTICLE_LOCALES = {version: {'zh-CN': BASE_URL + f'blog/v{version}/',
                            'en': BASE_URL + f'en/blog/v{version}/',
                            'x-default': BASE_URL + f'blog/v{version}/'}
                   for version in ('1.4.0', '1.4.1', '1.4.2')}
ANALYTICS_SCRIPT = 'https://www.googletagmanager.com/gtag/js?id=G-EKDF5J9PFF'


class Page(HTMLParser):
    def __init__(self, path):
        super().__init__(convert_charrefs=True)
        self.path = path
        self.ids = set()
        self.links = []
        self.locale = None
        self.h1_count = 0
        self.downloads = []
        self.meta = {}
        self.alternates = {}
        self.canonical = None
        self.structured_data = []
        self.json_buffer = None
        self.title = ''
        self.in_title = False
        self.analytics_count = 0
        self.feed(path.read_text())

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if 'id' in attrs:
            assert attrs['id'] not in self.ids, f'Duplicate ID in {self.path.name}'
            self.ids.add(attrs['id'])
        if tag == 'html':
            self.locale = attrs.get('lang')
        if tag == 'h1':
            self.h1_count += 1
        if tag == 'title':
            self.in_title = True
        if tag == 'meta':
            self.meta[attrs.get('name', attrs.get('property'))] = attrs.get('content', '')
        if tag == 'link' and attrs.get('rel') == 'canonical':
            self.canonical = attrs['href']
        if tag == 'link' and attrs.get('rel') == 'alternate':
            self.alternates[attrs.get('hreflang')] = attrs['href']
        if tag == 'script' and attrs.get('type') == 'application/ld+json':
            self.json_buffer = ''
        if tag == 'img':
            assert 'alt' in attrs, 'Image has no alt attribute'
        for key in ('href', 'src', 'data-dark', 'data-light', 'data-windows-dark', 'data-windows-light'):
            if key in attrs:
                self.links.append(attrs[key])
        if tag == 'a' and attrs.get('href', '').endswith(('.dmg', '.exe')):
            self.downloads.append(attrs['href'])
        if tag in ('script', 'img') or (tag == 'link' and attrs.get('rel') == 'stylesheet'):
            target = attrs.get('src', attrs.get('href', ''))
            if tag == 'script' and target == ANALYTICS_SCRIPT:
                assert 'async' in attrs, 'Analytics must load asynchronously'
                self.analytics_count += 1
            else:
                assert not urlsplit(target).netloc, 'Only the approved Google tag may use an external src; Clarity uses its inline loader'

    def handle_data(self, data):
        if self.in_title:
            self.title += data
        if self.json_buffer is not None:
            self.json_buffer += data

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False
        if tag == 'script' and self.json_buffer is not None:
            self.structured_data.append(json.loads(self.json_buffer))
            self.json_buffer = None


def main():
    pages = {path.resolve(): Page(path) for path in SITE.rglob('*.html')}
    assert len(pages) == 10, 'Expected two homepages, two GOST guides and six release articles'
    assert {p.locale for p in pages.values()} == {'zh-CN', 'en'}
    for path, page in pages.items():
        parts = path.relative_to(SITE.resolve()).parts
        is_article = 'blog' in parts
        is_guide = 'gost' in parts
        version = parts[parts.index('blog') + 1].removeprefix('v') if is_article else VERSION
        locales = ARTICLE_LOCALES[version] if is_article else GUIDE_LOCALES if is_guide else LOCALES
        base = f'https://github.com/oliver804/Local-Route-Launcher/releases/download/v{version}/Local-Route-Launcher-{version}-'
        suffixes = ['arm64.dmg', 'windows-x64-setup.exe']
        if version != '1.4.0':
            suffixes.append('x86_64.dmg')
        downloads = {base + suffix for suffix in suffixes}
        assert page.h1_count == 1, 'Expected one primary heading'
        assert page.analytics_count == 1, 'Expected one Google tag per page'
        assert path.read_text().count("gtag('config', 'G-EKDF5J9PFF');") == 1, 'Missing or duplicate Analytics configuration'
        assert 'clarity-tracking' in page.ids, 'Missing Clarity loader'
        assert path.read_text().count('"https://www.clarity.ms/tag/"+i') == 1, 'Missing or duplicate Clarity script injection'
        assert path.read_text().count('})(window, document, "clarity", "script", "z5pd48bgrz");') == 1, 'Incorrect Clarity project configuration'
        if is_guide:
            assert not page.downloads and '../#download' in page.links, 'Guide must link to its localized download picker'
        else:
            assert len(page.downloads) == len(downloads) + (0 if is_article else 1) and set(page.downloads) == downloads, 'Wrong release link'
        assert page.canonical == locales[page.locale], 'Incorrect canonical URL'
        assert page.alternates == locales, 'Incomplete reciprocal language links'
        assert page.meta.get('description'), 'Missing search description'
        assert 'Local Route Launcher' in page.title, 'Search title does not identify the project'
        if not is_article and not is_guide:
            html = path.read_text()
            assert all(term in html for term in ('ChatGPT', 'Antigravity App', 'Antigravity IDE', 'macOS', 'Windows')), 'Home page omits a supported app or platform'
            assert 'aria-labelledby="apps-title"' in html, 'Missing supported-app overview'
            assert 'gost/' in page.links, 'Home page must link to the GOST setup guide'
        assert page.meta.get('og:title') == page.title, 'Search and sharing titles differ'
        assert page.meta.get('og:description') == page.meta['description'], 'Search and sharing descriptions differ'
        for verification in ('google-site-verification', 'msvalidate.01', 'baidu-site-verification', 'sogou_site_verification'):
            assert page.meta.get(verification), f'Missing ownership verification: {verification}'
        assert page.meta['msvalidate.01'] == '65FC2BE70902B9C77D71057AD7075020', 'Incorrect Bing verification token'
        assert 'noindex' not in page.meta.get('robots', '').lower(), 'Page excludes search indexing'
        assert page.meta.get('og:url') == page.canonical, 'Share URL differs from canonical'
        assert page.meta.get('og:title') and page.meta.get('og:description'), 'Missing share metadata'
        image = page.meta.get('og:image', '')
        image_file = SITE / image.removeprefix(BASE_URL)
        assert image.startswith(BASE_URL) and image_file.is_file(), 'Missing share image'
        if not is_article:
            assert page.meta['twitter:image'] == image and page.meta['twitter:image:alt'] == page.meta['og:image:alt']
            with image_file.open('rb') as handle:
                png_header = handle.read(24)
            assert png_header[:8] == b'\x89PNG\r\n\x1a\n'
            size = (int(page.meta['og:image:width']), int(page.meta['og:image:height']))
            assert struct.unpack('>II', png_header[16:24]) == size, 'Share image dimensions are stale'
        assert len(page.structured_data) == 1, 'Expected one application description'
        app = page.structured_data[0]
        if is_article:
            assert app['@type'] == 'BlogPosting' and app['headline'] == page.title
            assert app['url'] == page.canonical and app['description'] == page.meta['description']
            assert app['author']['name'] == 'Oliver' and app['inLanguage'] == page.locale
            assert app['image'].startswith(BASE_URL) and (SITE / app['image'].removeprefix(BASE_URL)).is_file()
        elif is_guide:
            assert app['@type'] == 'WebPage' and app['name'] == page.title
            assert app['url'] == page.canonical and app['description'] == page.meta['description']
            assert app['image'] == image and app['inLanguage'] == page.locale
        else:
            assert app['@type'] == 'SoftwareApplication' and app['name'] == 'Local Route Launcher'
            assert app['softwareVersion'] == VERSION and set(app['downloadUrl']) == downloads, 'Stale app schema'
            assert app['url'] == page.canonical and app['offers']['price'] == 0
            assert app['description'] == page.meta['description'], 'App description differs from page metadata'
            assert len(app['operatingSystem']) == 2 and app['featureList'] and app['softwareRequirements'], 'Missing app compatibility or features'
            assert app['releaseNotes'].endswith(f'/releases/tag/v{VERSION}'), 'Stale release notes link'
            assert len(app['screenshot']) == 3 and image in app['screenshot'], 'Expected macOS, Windows and GOST screenshots'
            for screenshot in app['screenshot']:
                assert screenshot.startswith(BASE_URL) and (SITE / screenshot.removeprefix(BASE_URL)).is_file(), 'Missing app screenshot'
        assert 'aggregateRating' not in app and 'review' not in app, 'Do not invent ratings or reviews'
        for link in page.links:
            parsed = urlsplit(link)
            if parsed.scheme or parsed.netloc:
                assert parsed.scheme in ('https', 'mailto'), f'Unexpected link scheme: {parsed.scheme}'
                continue
            assert not parsed.path.startswith('/'), 'Use relative paths for GitHub project Pages'
            target = (path.parent / unquote(parsed.path)).resolve() if parsed.path else path
            assert target.is_relative_to(SITE.resolve()), 'Link escapes public site'
            if target.is_dir():
                target /= 'index.html'
            assert target.is_file(), f'Missing local target: {link}'
            if parsed.fragment:
                assert target in pages and unquote(parsed.fragment) in pages[target].ids, f'Missing anchor: {link}'
        print(f'PASS: {path.relative_to(SITE.resolve())}: links, assets, locale, downloads and SEO metadata')
    ns = {'s': 'http://www.sitemaps.org/schemas/sitemap/0.9', 'x': 'http://www.w3.org/1999/xhtml'}
    entries = ET.parse(SITE / 'sitemap.xml').getroot().findall('s:url', ns)
    all_locales = (LOCALES, GUIDE_LOCALES, *ARTICLE_LOCALES.values())
    sitemap_locales = {url: locales for locales in all_locales for url in locales.values()}
    assert len(entries) == len(sitemap_locales) and {e.findtext('s:loc', namespaces=ns) for e in entries} == sitemap_locales.keys()
    for entry in entries:
        loc = entry.findtext('s:loc', namespaces=ns)
        locales = sitemap_locales[loc]
        alternates = {link.attrib['hreflang']: link.attrib['href'] for link in entry.findall('x:link', ns)}
        assert alternates == locales, 'Sitemap language links differ from pages'
    expected = {'index.html', 'en/index.html', 'gost/index.html', 'en/gost/index.html', 'blog/v1.4.0/index.html',
                'en/blog/v1.4.0/index.html', 'blog/v1.4.1/index.html', 'en/blog/v1.4.1/index.html', 'blog/v1.4.2/index.html', 'en/blog/v1.4.2/index.html', 'style.css', 'app.js', '.nojekyll',
                'sitemap.xml', 'assets/icon.png', 'assets/preview-dark.png', 'assets/preview-light.png', 'assets/preview-dark.en.png', 'assets/preview-light.en.png', 'assets/windows-dark.png', 'assets/windows-light.png', 'assets/windows-dark.en.png', 'assets/windows-light.en.png'}
    expected.update(f'assets/{name}{locale}.png' for name in ('macos-dark', 'macos-light', 'gost-servers', 'gost-manage') for locale in ('', '.en'))
    actual = {str(p.relative_to(SITE)) for p in SITE.rglob('*') if p.is_file()}
    assert actual == expected, 'Unexpected or missing deployed files'
    print(f'PASS: bilingual sitemap and deployment allowlist ({len(actual)} public files)')


if __name__ == '__main__':
    main()
