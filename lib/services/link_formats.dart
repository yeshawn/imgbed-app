/// Link formats offered by the web UI, built locally from the file URL.
String plainLink(String url) => url;

String markdownLink(String url, String fileName) => '![$fileName]($url)';

String htmlLink(String url, String fileName) =>
    '<img src="$url" alt="$fileName">';

String bbcodeLink(String url) => '[img]$url[/img]';

enum LinkFormat { plain, markdown, html, bbcode }

extension LinkFormatX on LinkFormat {
  String get label => switch (this) {
        LinkFormat.plain => 'Plain link',
        LinkFormat.markdown => 'Markdown',
        LinkFormat.html => 'HTML',
        LinkFormat.bbcode => 'BBCode',
      };

  String format(String url, String fileName) => switch (this) {
        LinkFormat.plain => plainLink(url),
        LinkFormat.markdown => markdownLink(url, fileName),
        LinkFormat.html => htmlLink(url, fileName),
        LinkFormat.bbcode => bbcodeLink(url),
      };
}
