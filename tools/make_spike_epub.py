#!/usr/bin/env python3
"""Generate a small, valid EPUB 3 test book (spike + later tests).

Deterministic, no network. Output: assets/spike/reading_room.epub —
"The Reading Room", three chapters of original prose with deliberate
typography (headings, emphasis, quotes) and numbers/dates that exercise
the TTS text rules later (240 vols., $36.00, 3/14, 1.299,50, 5:30 pm,
21,5 degrees, 020 7946 0018).

Run: python3 tools/make_spike_epub.py
"""
import zipfile
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "spike" / "reading_room.epub"

CONTAINER = """<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
"""

OPF = """<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="uid">urn:uuid:e0000000-0000-4000-8000-000000000001</dc:identifier>
    <dc:title>The Reading Room</dc:title>
    <dc:creator>E-Books Spike</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-11-27T00:00:00Z</meta>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
    <item id="ch2" href="ch2.xhtml" media-type="application/xhtml+xml"/>
    <item id="ch3" href="ch3.xhtml" media-type="application/xhtml+xml"/>
    <item id="css" href="style.css" media-type="text/css"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
    <itemref idref="ch2"/>
    <itemref idref="ch3"/>
  </spine>
</package>
"""

NAV = """<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<head><title>Navigation</title></head>
<body>
  <nav epub:type="toc" id="toc">
    <h1>Contents</h1>
    <ol>
      <li><a href="ch1.xhtml">I. On Reading Aloud</a></li>
      <li><a href="ch2.xhtml">II. The Library Ledger</a></li>
      <li><a href="ch3.xhtml">III. A Note on Dictionaries</a></li>
    </ol>
  </nav>
</body>
</html>
"""

CSS = """body { font-family: serif; margin: 0.8em; }
h1 { font-size: 1.5em; text-align: center; margin-top: 2em; }
h2 { font-size: 1.2em; }
blockquote { margin: 1em 2em; font-style: italic; }
em { font-style: italic; }
"""

CHAPTERS = {
    "ch1": (
        "On Reading Aloud",
        [
            "There is a particular pleasure in hearing a book read aloud, and it "
            "is not the same pleasure as reading it alone. The voice gives the "
            "sentences a shape in the air, a beginning and an end that the eye "
            "alone supplies more slowly. People who read on tablets know this: "
            "a voice that follows the highlighted word keeps the page moving even "
            "when the eyes wander.",
            "A machine that speaks a book well does two unglamorous things "
            "constantly. It decides where one sentence stops and the next begins, "
            "and it decides how long to hold each sound. Get those two decisions "
            "right for four hours at a stretch and no one calls it a machine "
            "anymore; they just turn it off when the chapter ends.",
            "<blockquote>The best narrator in a library is the one you forget "
            "is there.</blockquote>",
        ],
    ),
    "ch2": (
        "The Library Ledger",
        [
            "The old ledger of the municipal library was kept with great care. "
            "On March 14, 1931, the bookseller delivered 240 volumes; the clerk "
            "wrote the total in the margin as 240 vols., $36.00, and initialled "
            "the entry. A century later someone will want to know whether that "
            "was 240 books or 240 shelves, and the margin will have the answer.",
            "Numbers are the first thing a reading machine must be careful with. "
            "The date 3/14 may be a day in March or a ratio of three to fourteen; "
            "the figure 1.299,50 means five euros in one country and a version "
            "number in another. The ledger clerk never had this problem. He had "
            "a pencil, and the money was right there.",
            "By 5:30 pm the shelves were full. The 21,5 degrees of the heating "
            "room made the paper smell warm, and the librarian noted 3.5 m of "
            "new shelving on the inventory sheet, beside the phone number 020 "
            "7946 0018 of the delivery firm.",
        ],
    ),
    "ch3": (
        "A Note on Dictionaries",
        [
            "When a word is highlighted in the middle of a sentence, the reader "
            "is not looking for the definition in the abstract; they are looking "
            "for what it means <em>here</em>, in this sentence, in this book. A good "
            "dictionary card gives the senses in order of likelihood, an example "
            "close to the current context, and a speaker button, because hearing "
            "the word said is half of knowing it.",
            "Homographs are the small cruelty of English. The <em>read</em> in "
            "“I read it yesterday” and the <em>read</em> in “you will read it "
            "tomorrow” are different words wearing the same spelling. Machines "
            "handle them with rules and a little statistics, and they are usually "
            "right, which is to say they fail in ways people notice and then "
            "forgive.",
            "The dictionary of a book app should be quiet: a card, a definition, "
            "an example, a speaker. Nothing more. The reader is in the middle of a "
            "story and will be back in the middle of it in two seconds; the "
            "app's whole job is not to interrupt the story while answering the "
            "question.",
        ],
    ),
}


def chapter_html(ch: str, title: str, paras: list[str]) -> str:
    body = "\n".join(
        p if p.startswith("<blockquote>") else f"<p>{p}</p>" for p in paras
    )
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<head>
  <title>{title}</title>
  <link rel="stylesheet" href="style.css"/>
</head>
<body>
  <h1>{title}</h1>
  {body}
</body>
</html>
"""


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(OUT, "w") as z:
        # mimetype must be first and stored uncompressed (EPUB spec)
        zi = zipfile.ZipInfo("mimetype")
        zi.compress_type = zipfile.ZIP_STORED
        z.writestr(zi, "application/epub+zip")
        z.writestr("META-INF/container.xml", CONTAINER)
        z.writestr("OEBPS/content.opf", OPF)
        z.writestr("OEBPS/nav.xhtml", NAV)
        z.writestr("OEBPS/style.css", CSS)
        for ch, (title, paras) in CHAPTERS.items():
            z.writestr(f"OEBPS/{ch}.xhtml", chapter_html(ch, title, paras))
    print(f"ok: {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
