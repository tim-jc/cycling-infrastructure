#!/usr/bin/env python3
"""Split only the recognised native MariaDB final-view suffix; no SQL rewriting."""

import gzip
import re
import sys
from pathlib import Path

MAX_LINE = 64 * 1024 * 1024
MARKER = re.compile(rb"-- (Temporary table|Final view) structure for view `([a-zA-Z0-9_]+)`\n")
FOOTER = b"/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;\n"
COMPLETE = re.compile(rb"-- Dump completed on [^\r\n]+\n")
VIEW_PREFIX = b"/*!50001 VIEW `"


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def final_block(name, lines):
    """Validate the native envelope, leaving the actual SELECT untouched."""
    prefix = [
        b"/*!50001 DROP VIEW IF EXISTS `" + name + b"`*/;",
        b"/*!50001 SET @saved_cs_client = @@character_set_client */;",
        b"/*!50001 SET @saved_cs_results = @@character_set_results */;",
        b"/*!50001 SET @saved_col_connection = @@collation_connection */;",
    ]
    compact = [re.sub(rb" +", b" ", line.strip()) for line in lines[:9]]
    require(compact[:4] == prefix, "unexpected final-view preamble")
    settings = (
        rb"/\*!50001 SET character_set_client = [a-zA-Z0-9_]+ \*/;",
        rb"/\*!50001 SET character_set_results = [a-zA-Z0-9_]+ \*/;",
        rb"/\*!50001 SET collation_connection = [a-zA-Z0-9_]+ \*/;",
        rb"/\*!50001 CREATE ALGORITHM=(UNDEFINED|MERGE|TEMPTABLE) \*/",
        rb"/\*!50013 DEFINER=`[^`\r\n]+`@`[^`\r\n]+` SQL SECURITY (DEFINER|INVOKER) \*/",
    )
    require(len(lines) == 13 and all(re.fullmatch(pattern, line) for pattern, line in
                                    zip(settings, compact[4:])), "unsupported final-view envelope")
    statement = lines[9]
    require(statement.startswith(VIEW_PREFIX + name + b"` AS ") and
            statement.endswith(b" */;\n"), "unsupported final-view statement")
    require([re.sub(rb" +", b" ", line.strip()) for line in lines[10:]] == [
        b"/*!50001 SET character_set_client = @saved_cs_client */;",
        b"/*!50001 SET character_set_results = @saved_cs_results */;",
        b"/*!50001 SET collation_connection = @saved_col_connection */;",
    ], "unexpected final-view session reset")


def split(source, schema, directory):
    expected_schema = f"Database: {schema}".encode()
    header = []
    seen_schema = seen_native = False
    phase = "header"
    placeholders = set()
    views = set()
    pending_placeholder = current = None
    block = []
    footer = []
    with (
        gzip.open(source, "rb") as stream,
        (directory / f"{schema}.base.sql").open("xb") as base,
        (directory / f"{schema}.views.sql").open("xb") as deferred,
    ):
        for number, line in enumerate(iter(lambda: stream.readline(MAX_LINE + 1), b""), start=1):
            require(len(line) <= MAX_LINE and line.endswith(b"\n"), f"unsupported line length at {number}")
            if phase == "header":
                require(len(line) <= 4096 and (
                    line.startswith(b"--") or line == b"\n" or
                    re.fullmatch(rb"/\*![0-9]{5} SET [^\n]* \*/;\n", line) or
                    re.fullmatch(rb"/\*M![0-9]{6} SET [^\n]* \*/;\n", line) or
                    line.rstrip() == rb"/*M!999999\- enable the sandbox mode */"
                ), "unrecognised statement in dump header")
                header.append(line)
                require(len(header) <= 40, "native dump session header not recognised")
                if re.match(rb"-- MariaDB dump [^\n]+\n", line):
                    seen_native = True
                if line.startswith(b"-- Host:"):
                    seen_schema = line.rstrip().endswith(expected_schema)
                if line.startswith(b"/*M!100616 SET NOTE_VERBOSITY=") or line == b"\n" and any(
                        item.startswith(b"/*!40101 SET @OLD_SQL_MODE=") for item in header):
                    require(seen_native and seen_schema, "dump client or schema header mismatch")
                    require(any(item.startswith(b"/*!40103 SET @OLD_TIME_ZONE=") for item in header)
                            and any(item.startswith(b"/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=") for item in header),
                            "missing native session settings")
                    base.writelines(header)
                    phase = "base"
                continue
            if line == FOOTER:
                require(phase in ("base", "views"), "duplicate native footer")
                if current is not None:
                    final_block(current, block)
                require(pending_placeholder is None and views == placeholders, "missing placeholder or final view")
                phase = "footer"
            if phase == "footer":
                require(len(line) <= 4096, "oversized native footer line")
                footer.append(line)
                require(len(footer) <= 15, "oversized native footer")
                continue
            marker = MARKER.fullmatch(line)
            if marker and marker[1] == b"Final view":
                name = marker[2]
                require(name in placeholders and name not in views, "unknown or duplicate final view")
                if current is not None:
                    final_block(current, block)
                else:
                    require(pending_placeholder is None, "unresolved placeholder")
                    deferred.writelines(header)
                phase, current, block = "views", name, []
                views.add(name)
                deferred.write(line)
                continue
            require(not line.startswith((b"-- Final view structure", b"-- Temporary table structure for view"))
                    or marker is not None, "unrecognised view marker")
            if phase == "views":
                if line not in (b"--\n", b"\n"):
                    require(line.startswith(VIEW_PREFIX) or len(line) <= 4096, "oversized view envelope")
                    block.append(line)
                    require(len(block) <= 13, "unexpected content in final-view suffix")
                deferred.write(line)
            else:
                require(not line.startswith((VIEW_PREFIX, b"/*!50013 DEFINER=")),
                        "final-view statement outside native final section")
                if marker:
                    require(pending_placeholder is None and marker[2] not in placeholders,
                            "duplicate or unresolved placeholder")
                    pending_placeholder = marker[2]
                if line.startswith(b"/*!50001 CREATE VIEW "):
                    require(pending_placeholder is not None and line == (
                        b"/*!50001 CREATE VIEW `" + pending_placeholder + b"` AS SELECT\n"
                    ), "unexpected placeholder definition")
                    placeholders.add(pending_placeholder)
                    pending_placeholder = None
                base.write(line)
        require(phase == "footer" and COMPLETE.fullmatch(footer[-1]), "missing native completion footer")
        footer_expected = [
            FOOTER,
            b"/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;\n",
            b"/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;\n",
            b"/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;\n",
            b"/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;\n",
            b"/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;\n",
            b"/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;\n",
        ]
        actual = [line for line in footer[:-1] if line != b"\n"]
        require(actual in (footer_expected, footer_expected + [
            b"/*M!100616 SET NOTE_VERBOSITY=@OLD_NOTE_VERBOSITY */;\n"
        ]), "unrecognised native footer")
        base.writelines(footer)
        if views:
            deferred.writelines(footer)
    print(f"{schema}: foundation planned; {len(views)} final views deferred")


if __name__ == "__main__":
    try:
        split(sys.argv[1], sys.argv[2], Path(sys.argv[3]))
    except (OSError, EOFError, ValueError) as error:
        sys.exit(f"Unsupported or damaged MariaDB dump: {error}")
