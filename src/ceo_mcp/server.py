"""Command-line entry point.

    ceo-mcp                     run the MCP server over stdio (default)
    ceo-mcp --http --port 8000  run over Streamable HTTP
    ceo-mcp check [REO]         query the live register and load one study, to verify access
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys

from .state import State, merged_id
from .tools import create_server


async def _check(reo: str) -> int:
    from . import stats

    state = State()
    try:
        print(f"Cache directory: {state.settings.cache_dir}")
        rows = await state.client.query({"$select": "count(reo) AS n"})
        print(f"Register reachable: {rows[0]['n']} studies.")
        if merged_id(reo):
            print(f"Merged dataset {merged_id(reo)}: downloading or checking for a new version...")
        else:
            study = await state.study(reo)
            print(f"REO {study.reo}: {study.title}")
            print(f"  documents: {', '.join(study.documents) or 'none'}")
            print(f"  microdata: {', '.join(f.format for f in study.microdata) or 'none'}")
            if not study.microdata:
                return 0
        ds = await state.dataset(reo)
        print(f"  loaded {ds.file.url}: {ds.n_rows} rows, {len(ds.variables)} variables")
        print(f"  detected weight: {ds.detect_weight()}")
        if ds.design_variables():
            print(f"  design variables: {ds.design_variables()}")
        if ds.merged and ds.resolve("REO"):
            waves = sorted(ds.column("REO").dropna().astype(int).unique())
            print(f"  waves: {len(waves)} (REO {waves[0]} to {waves[-1]})")
        labelled = [v for v in ds.variables if ds.value_labels.get(v)]
        if labelled and not ds.merged:
            res = stats.frequencies(ds, labelled[0])
            print(f"  example frequencies for {labelled[0]}:")
            print(json.dumps(res["rows"][:6], ensure_ascii=False, indent=2))
        return 0
    except Exception as exc:  # report and fail
        print(f"Check failed: {exc}", file=sys.stderr)
        return 1
    finally:
        await state.client.aclose()


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(prog="ceo-mcp", description="MCP server for the CEO opinion study register.")
    sub = parser.add_subparsers(dest="command")
    check = sub.add_parser("check", help="Verify access to the live register and microdata.")
    check.add_argument(
        "reo", nargs="?", default="1169",
        help="REO number or merged dataset (e.g. bop_presencial) to load; default 1169. "
        "Use it to download a large merged file before using it from a client.",
    )
    parser.add_argument("--http", action="store_true", help="Serve over Streamable HTTP instead of stdio.")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8000)
    args = parser.parse_args(argv)

    if args.command == "check":
        sys.exit(asyncio.run(_check(args.reo)))

    server = create_server()
    if args.http:
        server.run("streamable-http", host=args.host, port=args.port)
    else:
        server.run("stdio")


if __name__ == "__main__":
    main()
