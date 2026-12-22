import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

/// How a block of book text is styled.
enum BlockKind { heading, paragraph }

/// One heading or paragraph of plain text pulled from chapter HTML.
class TextBlock {
  const TextBlock(this.kind, this.text);

  final BlockKind kind;
  final String text;
}

const Set<String> _headings = <String>{'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
const Set<String> _leaves = <String>{'p', 'li', 'blockquote', 'pre', 'dd'};
const Set<String> _skipped = <String>{'head', 'script', 'style', 'nav'};

final RegExp _space = RegExp(r'\s+');

/// Flattens chapter [source] HTML into headings and paragraphs of plain
/// text. Inline markup is dropped; the pager draws its own typography.
List<TextBlock> extractBlocks(String source) {
  final dom.Element? body = html.parse(source).body;
  final List<TextBlock> out = <TextBlock>[];
  if (body == null) {
    return out;
  }
  void add(BlockKind kind, String raw) {
    final String text = raw.replaceAll(_space, ' ').trim();
    if (text.isNotEmpty) {
      out.add(TextBlock(kind, text));
    }
  }

  void walk(dom.Node node) {
    if (node is dom.Text) {
      add(BlockKind.paragraph, node.text);
      return;
    }
    if (node is! dom.Element) {
      return;
    }
    final String name = node.localName ?? '';
    if (_skipped.contains(name)) {
      return;
    }
    if (_headings.contains(name)) {
      add(BlockKind.heading, node.text);
    } else if (_leaves.contains(name)) {
      add(BlockKind.paragraph, node.text);
    } else {
      node.nodes.forEach(walk);
    }
  }

  body.nodes.forEach(walk);
  return out;
}
