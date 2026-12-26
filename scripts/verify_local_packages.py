#!/usr/bin/env python3
"""Check development package ownership without fetching or building anything."""
import json
from pathlib import Path
import subprocess

repo = Path(__file__).resolve().parents[1]
workspace = repo.parents[1]
project = repo / 'MorphoVu.xcodeproj/project.pbxproj'
objects = json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', str(project)]))['objects']
expected = {'SpatialInput', 'MathInputCore', 'ManifoldCore', 'CPPSymEngine',
            'DrJitCore', 'LispPadCore', 'KelvinCAS', 'TektonParsers', 'DiffLangSwift'}
local = set()
for obj in objects.values():
    if obj.get('isa') == 'XCRemoteSwiftPackageReference':
        raise SystemExit('Unexpected remote app package: ' + obj['repositoryURL'])
    if obj.get('isa') == 'XCLocalSwiftPackageReference':
        path = (repo / obj['relativePath']).resolve()
        parent = 'ProjectsGitHub' if path.name == 'DiffLangSwift' else 'Packages'
        assert path.parent == workspace / parent, path
        assert (path / 'Package.swift').is_file(), path
        local.add(path.name)
assert local == expected, (local, expected)
for package, dependency in [('LispPadCore', 'swift-lispkit'), ('swift-lispkit', 'swift-markdownkit')]:
    manifest = (workspace / 'Packages' / package / 'Package.swift').read_text()
    assert f'.package(path: "../{dependency}")' in manifest, (package, dependency)
print('Verified 9 local app packages and the local LispKit → MarkdownKit chain.')
