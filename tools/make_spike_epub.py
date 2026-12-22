#!/usr/bin/env python3
"""Generate a small, valid EPUB 3 test book (spike + later tests).

Deterministic, no network. Output: assets/spike/reading_room.epub —
"The Reading Room", eight chapters of original prose with deliberate
typography (headings, emphasis, quotes) and numbers/dates that exercise
the TTS text rules later (240 vols., $36.00, 3/14, 1.299,50, 5:30 pm,
21,5 degrees, 020 7946 0018). Chapters are long enough that paginated
readers show several screens per chapter, so page turning has somewhere
to go.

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

CSS = """body { font-family: serif; margin: 0.8em; }
h1 { font-size: 1.5em; text-align: center; margin-top: 2em; }
h2 { font-size: 1.2em; }
blockquote { margin: 1em 2em; font-style: italic; }
em { font-style: italic; }
"""

ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

CHAPTERS: dict[str, tuple[str, list[str]]] = {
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
            "The old readers disagreed about pace. Some wanted the voice to rush "
            "the dialogue and linger on the descriptions; others wanted the "
            "reverse. The compromise they arrived at is the one most reading "
            "machines still use: a steady speed, a breath at the paragraph, and "
            "no opinion of their own about what matters.",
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
            "Ledgers are the memory a building keeps about itself. When the "
            "library moved in 1968 the ledger stayed behind in a cupboard, and "
            "for thirty years the only record of what the room once held was a "
            "smell of paper glue and a pencil line no one could read.",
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
    "ch4": (
        "On Margins",
        [
            "Every second-hand book carries two texts: the printed one and the "
            "pencil one. The reader who underlines a sentence is arguing with "
            "the author in the only medium the author cannot answer, and the "
            "next reader to open the book inherits the argument without the "
            "history.",
            "Librarians have rules about pencil. Some allow it freely, some "
            "allow it in the margins only, some allow it never. The rule that "
            "survives everywhere is the one about the spine: never break it, "
            "because a broken spine is a book that will not stay open at the "
            "page it loves.",
            "The margins are also where books keep their jokes. A drawing of a "
            "cat beside a paragraph about silence; a question mark beside a "
            "sentence that never had an answer. None of it is in the catalogue. "
            "All of it is in the book.",
            "When an app highlights a word it is writing in the margin for the "
            "first time, and it should know that margins are personal. A mark "
            "someone else made is a suggestion, not a fact.",
        ],
    ),
    "ch5": (
        "The Catalogue Card",
        [
            "Before screens there was the card: a rectangle of paper, one book "
            "per card, typed in a typeface chosen so that six rows could not be "
            "confused with six others. The card catalogue was the internet of "
            "its day, slow and physical and surprisingly kind.",
            "To find a book you walked. The walk was not a flaw; it was the "
            "interface. Between the shelf you wanted and the shelf you found "
            "something stood, and sometimes the thing you wanted was the thing "
            "you noticed standing there.",
            "Cross-references were the cards' one hyperlink: see also, see. A "
            "reader following see-also chains across the room was browsing in "
            "the truest sense, arriving somewhere by a route nobody designed.",
            "The last catalogue was switched off on a Tuesday. The cards were "
            "kept, because people kept asking for the drawers to be opened, and "
            "once a year the library let them browse the paper internet for an "
            "afternoon.",
        ],
    ),
    "ch6": (
        "Night Shift",
        [
            "At night the library is a different building. The lights run in "
            "rows and only some of them are on, the heating ticks down, and the "
            "sound of a stamp is the loudest thing in the world for a kilometre "
            "around.",
            "The night clerk's round is a literature of its own: check the doors, "
            "check the clocks, check that the radiator in the children's room is "
            "not kissing the bookshelf. The round ends with the tea, and the tea "
            "ends with the signing of the book, which is the ledger, which is "
            "the memory.",
            "Readers who work late pick the same seats. They do not admit to "
            "this. The seats do not admit it either. The table by the window has "
            "a pencil groove worn into it by someone who read there every "
            "night for eleven years and never wrote anything down.",
            "When the night shift ends the building does not feel empty so much "
            "as finished. The books close themselves, politely, and wait for "
            "the morning round.",
        ],
    ),
    "ch7": (
        "Borrowing",
        [
            "Lending a book is a small act of trust with a date on it. The "
            "borrower promises to return a piece of another person's attention; "
            "the library promises to pretend the promise was kept when it was "
            "not.",
            "Overdue notices are the library's way of apologising for forgetting "
            "you. They are also, read closely, a record of what people value "
            "enough to lose: the notice file is full of poetry collections and "
            "almost never full of cookbooks.",
            "The fines were abolished in this city in 1994 and the books came "
            "back. It is a small argument for the goodness of readers that "
            "administrators everywhere keep testing and keep losing.",
            "Interlibrary loan is the borrowing of borrowing: a book travels by "
            "post between buildings that do not know each other, in a sleeve "
            "with both libraries' stamps on it, like a passport for something "
            "that only wants to be read.",
        ],
    ),
    "ch8": (
        "Closing Time",
        [
            "At six the librarian walks the rows with a hand lamp and checks "
            "for the things people leave: gloves, tickets, a single earring, the "
            "bookmark of a novel the reader has decided not to finish.",
            "The finished novel is a genre of its own. It ends at the chapter "
            "where the reader's life interrupted, and the bookmark waits at "
            "that chapter forever, a door left ajar in a room nobody will enter "
            "again this year.",
            "Lights out in rows, heating down in rows, the stamp in its drawer. "
            "The building locks itself around ten thousand unfinished sentences "
            "and keeps them safely until morning.",
            "Tomorrow someone will open the book at the bookmark and continue "
            "as if nothing had happened, which is the only kind of continuation "
            "a library can offer.",
        ],
    ),
}


def _opf(chapters: dict[str, tuple[str, list[str]]]) -> str:
    manifest = "\n".join(
        f'    <item id="{key}" href="{key}.xhtml" '
        f'media-type="application/xhtml+xml"/>'
        for key in chapters
    )
    spine = "\n".join(f'    <itemref idref="{key}"/>' for key in chapters)
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="uid">urn:uuid:e0000000-0000-4000-8000-000000000001</dc:identifier>
    <dc:title>The Reading Room</dc:title>
    <dc:creator>E-Books Spike</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-12-22T00:00:00Z</meta>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
{manifest}
    <item id="css" href="style.css" media-type="text/css"/>
  </manifest>
  <spine>
{spine}
  </spine>
</package>
"""


def _nav(chapters: dict[str, tuple[str, list[str]]]) -> str:
    items = "\n".join(
        f'      <li><a href="{key}.xhtml">{ROMAN[i]}. {title}</a></li>'
        for i, (key, (title, _)) in enumerate(chapters.items())
    )
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<head><title>Navigation</title></head>
<body>
  <nav epub:type="toc" id="toc">
    <h1>Contents</h1>
    <ol>
{items}
    </ol>
  </nav>
</body>
</html>
"""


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
        z.writestr("OEBPS/content.opf", _opf(CHAPTERS))
        z.writestr("OEBPS/nav.xhtml", _nav(CHAPTERS))
        z.writestr("OEBPS/style.css", CSS)
        for ch, (title, paras) in CHAPTERS.items():
            z.writestr(f"OEBPS/{ch}.xhtml", chapter_html(ch, title, paras))
    print(f"ok: {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
