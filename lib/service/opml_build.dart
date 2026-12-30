import 'dart:developer' as developer;

import 'package:xml/xml.dart' as xml;

import '../state/podcast_group.dart';

class OmplOutline {
  final String? text;
  final String? xmlUrl;
  OmplOutline({this.text, this.xmlUrl});

  factory OmplOutline.parse(xml.XmlElement element) {
    return OmplOutline(
      text: element.getAttribute("text")?.trim(),
      xmlUrl: element.getAttribute("xmlUrl")?.trim(),
    );
  }
}

class PodcastsBackup {
  ///Group list for backup.
  final List<PodcastGroup?> groups;
  PodcastsBackup(this.groups) : assert(groups.isNotEmpty);

  xml.XmlNode omplBuilder() {
    var builder = xml.XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');
    builder.element(
      'opml',
      nest: () {
        builder.attribute('version', '2.0');
        builder.element(
          'head',
          nest: () {
            builder.element('title', nest: 'Tsacdop Feed Groups');
          },
        );
        builder.element(
          'body',
          nest: () {
            for (var group in groups) {
              builder.element(
                'outline',
                nest: () {
                  builder.attribute('text', '${group!.name}');
                  builder.attribute('title', '${group.name}');
                  for (var e in group.podcasts) {
                    builder.element(
                      'outline',
                      nest: () {
                        builder.attribute('type', 'rss');
                        builder.attribute('text', '${e.title}');
                        builder.attribute('title', '${e.title}');
                        builder.attribute('xmlUrl', e.rssUrl);
                      },
                      isSelfClosing: true,
                    );
                  }
                },
              );
            }
          },
        );
      },
    );
    return builder.buildDocument();
  }

  static Map<String?, List<OmplOutline>> parseOPML(String opml) {
    final data = <String?, List<OmplOutline>>{};
    final content = xml.XmlDocument.parse(opml);
    final root = content.rootElement;
    final head =
        root.getElement('head') ??
        content.findAllElements('head').firstOrNull;
    final titleElement =
        head?.getElement('title') ?? head?.findElements('title').firstOrNull;
    final title = titleElement?.innerText ?? '';
    developer.log(title, name: 'Import OPML');
    final body = root.getElement('body') ?? content.findAllElements('body').first;
    if (title != 'Tsacdop Feed Groups') {
      data['Home'] = [
        for (final ele in body.findAllElements('outline'))
          OmplOutline.parse(ele),
      ];
      return data;
    }

    for (final element in body.findElements('outline')) {
      final groupTitle = element.getAttribute('title');
      data[groupTitle] = [
        for (final ele in element.findElements('outline'))
          OmplOutline.parse(ele),
      ];
    }
    return data;
  }
}
