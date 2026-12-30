import 'package:xml/xml.dart';

class PodcastSoundbite {
  final double startTime;
  final double duration;
  final String info;

  PodcastSoundbite(this.startTime, this.duration, this.info);

  static PodcastSoundbite? parse(XmlElement? element) {
    if (element == null) {
      return null;
    }
    var startTime =
        double.tryParse(element.getAttribute("startTime") ?? '') ?? 0;
    var duration = double.tryParse(element.getAttribute("duration") ?? '') ?? 0;
    var info = element.innerText;

    return PodcastSoundbite(startTime, duration, info);
  }
}
