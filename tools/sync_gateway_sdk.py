#!/usr/bin/env python3
"""Generate Gateway Dart DTOs and API methods from the reviewed OpenAPI file.

Only api/gateway.dart and data/gateway.dart are generated. Authentication,
lossless JSON, SSE and multipart streaming remain application-owned transports.
"""

from __future__ import annotations
import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
import yaml

BACKEND_API_RELATIVE_PATH = Path('little-white-box-content-community/app/gateway/openapi.yaml')
GENERATED_FILES = ['api/gateway.dart', 'data/gateway.dart']
HEADER = '// Generated from app/gateway/openapi.yaml. DO NOT EDIT.\n\n'
PRIMITIVES = {'String', 'Object', 'num', 'int', 'double', 'bool'}


def default_backend_api_path(repo: Path) -> Path:
    for parent in repo.parents:
        candidate = parent / BACKEND_API_RELATIVE_PATH
        if candidate.is_file():
            return candidate
    return repo.parent / BACKEND_API_RELATIVE_PATH


def decode(kind: str, value: str) -> str:
    if kind.endswith('?'):
        return f'{value} == null ? null : {decode(kind[:-1], value)}'
    if kind == 'String':
        return f'{value}?.toString() ?? ""'
    if kind in ('Object', 'num'):
        return f'{value} ?? 0'
    if kind == 'int':
        return f'({value} is num) ? ({value} as num).toInt() : 0'
    if kind == 'double':
        return f'({value} is num) ? ({value} as num).toDouble() : 0.0'
    if kind == 'bool':
        return f'{value} ?? false'
    if kind.startswith('List<'):
        item = kind[5:-1]
        if item in PRIMITIVES:
            return f'List<{item}>.from({value} as List? ?? const [])'
        return f'(({value} ?? []) as List).map((i) => {item}.fromJson(Map<String,dynamic>.from(i as Map))).toList()'
    if kind.startswith('Map<'):
        return f'{kind}.from({value} as Map? ?? const {{}})'
    return f'{kind}.fromJson(Map<String,dynamic>.from({value} as Map? ?? const {{}}))'


def encode(kind: str, field: str) -> str:
    base = kind.removesuffix('?')
    access = field + ('?' if kind.endswith('?') else '')
    if base.startswith('List<'):
        if base[5:-1] not in PRIMITIVES:
            return f'{access}.map((i) => i.toJson()).toList()'
    elif base not in PRIMITIVES and not base.startswith('Map<'):
        return f'{access}.toJson()'
    return field


def parameter_only_types(spec: dict) -> set[str]:
    """Path and query arguments need no DTO unless reused in JSON."""
    parameters, payloads = set(), set()
    for item in spec.get('paths', {}).values():
        for operation in item.values():
            payloads.add(operation['x-response-type'])
            request = operation.get('x-request-type')
            content = operation.get('requestBody', {}).get('content', {})
            if 'application/json' in content:
                payloads.add(request)
            elif request:
                parameters.add(request)
    for schema in spec['components']['schemas'].values():
        for field in schema.get('properties', {}).values():
            payloads.update(re.findall(r'\w+', field.get('x-dart-type', '')))
    return parameters - payloads


def render_types(spec: dict) -> str:
    out = [HEADER]
    skip = parameter_only_types(spec) | {'PublicError'}
    for name, schema in sorted(spec['components']['schemas'].items()):
        if name in skip:
            continue
        fields = schema.get('properties', {})
        out.append(f'class {name} {{\n')
        for prop in fields.values():
            out.append(f'final {prop["x-dart-type"]} {prop["x-dart-name"]};\n')
        if fields:
            out.append(f'{name}({{\n')
            for prop in fields.values():
                required = 'required ' if prop['x-dart-required'] else ''
                default = ' = ' + prop['x-dart-default'] if 'x-dart-default' in prop else ''
                out.append(f'{required}this.{prop["x-dart-name"]}{default},\n')
            out.append('});\n')
        else:
            out.append(f'{name}();\n')
        out.append(f'factory {name}.fromJson(Map<String,dynamic> m) => {name}(\n')
        for key, prop in fields.items():
            out.append(f'{prop["x-dart-name"]}: ' + decode(prop['x-dart-type'], f"m['{key}']") + ',\n')
        out.append(');\nMap<String,dynamic> toJson() => {\n')
        for key, prop in fields.items():
            field = prop['x-dart-name']
            guard = f'if ({field} != null) ' if prop.get('x-dart-omit-null') else ''
            out.append(f"{guard}'{key}': {encode(prop['x-dart-type'], field)},\n")
        out.append('};\n}\n\n')
    return ''.join(out)


def render_api(spec: dict) -> str:
    out = [HEADER, "import 'api.dart';\nimport '../data/gateway.dart';\n\n"]
    for path, item in spec['paths'].items():
        route = re.sub(r'\{(\w+)\}', lambda m: '${Uri.encodeComponent(' + m[1] + '.toString())}', path)
        for verb, operation in item.items():
            name = operation['operationId']
            name = name[0].lower() + name[1:]
            req = operation.get('x-request-type')
            response = operation['x-response-type']
            fields = spec['components']['schemas'].get(req, {}).get('properties', {})
            params = operation.get('parameters', [])
            paths = [p['name'] for p in params if p['in'] == 'path']
            query = [p for p in params if p['in'] == 'query']

            # Streams and files have application-owned transports.
            content = operation.get('requestBody', {}).get('content', {})
            if operation.get('x-sse') or 'multipart/form-data' in content:
                if paths:
                    args = ', '.join(f'Object {key}' for key in paths)
                    out.append(f'String {name}Path({args}) => "{route}";\n\n')
                else:
                    out.append(f'const {name}Path = "{route}";\n\n')
                continue

            args = [f'{fields[key]["x-dart-type"].removesuffix("?")} {key}' for key in paths]
            options = []
            if verb != 'get':
                if 'application/json' in content:
                    args.append(f'{req} request')
                    options.append('data: request')
                else:
                    options.append('data: const {}')
            if query:
                # Only declared query fields can enter the URL. Their presence
                # is defined by the operation, independently of path/body DTOs.
                named, values = [], []
                for param in query:
                    key = param['name']
                    field = fields[key]
                    kind = field['x-dart-type'].removesuffix('?')
                    var = field['x-dart-name']
                    arg_type = f'required {kind}' if param.get('required') else f'{kind}?'
                    named.append(f'{arg_type} {var}')
                    values.append(f"'{key}': {var}")
                args.append('{' + ', '.join(named) + '}')
                options.append('query: {' + ', '.join(values) + '}')

            call = [f"'{verb.upper()}'", f'"{route}"', f'{response}.fromJson', *options]
            out.append(
                f'Future<{response}> {name}({", ".join(args)}) => apiRequest({", ".join(call)});\n\n'
            )
    return ''.join(out)


def generate(api: Path, destination: Path) -> None:
    spec = yaml.safe_load(api.read_text())
    if spec.get('openapi') != '3.0.3':
        raise ValueError('Gateway SDK requires OpenAPI 3.0.3')
    for rel, source in zip(GENERATED_FILES, (render_api(spec), render_types(spec))):
        path = destination / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source)
    subprocess.run(['dart', 'format', *(str(destination / rel) for rel in GENERATED_FILES)], check=True)


def copy_generated(src_root: Path, dest_root: Path, files: list[str]) -> None:
    for rel in files:
        destination = dest_root / rel
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src_root / rel, destination)


def generated_differences(src_root: Path, destinations: list[Path], files: list[str]) -> list[Path]:
    return [
        dest / rel
        for dest in destinations
        for rel in files
        if not (dest / rel).is_file() or (dest / rel).read_bytes() != (src_root / rel).read_bytes()
    ]


def main() -> int:
    repo = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--api')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    if args.check and not args.api:
        parser.error('--check requires an explicit --api path to the reviewed backend revision')
    api = Path(args.api).resolve() if args.api else default_backend_api_path(repo)
    if not api.is_file():
        print(f'OpenAPI contract not found: {api}', file=sys.stderr)
        return 1
    destinations = [repo / 'vendor/sdk_source', repo / 'lib/sdk']
    with tempfile.TemporaryDirectory(prefix='xbh-openapi-dart-') as temp:
        generated = Path(temp)
        generate(api, generated)
        if args.check:
            differences = generated_differences(generated, destinations, GENERATED_FILES)
            if differences:
                print('generated SDK drift detected:', file=sys.stderr)
                for p in differences:
                    print(p.relative_to(repo), file=sys.stderr)
                return 1
            print('generated SDK is current')
        else:
            for dest in destinations:
                copy_generated(generated, dest, GENERATED_FILES)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
