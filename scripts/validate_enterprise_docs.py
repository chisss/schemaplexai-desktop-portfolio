from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
documents = [root / 'README.md', root / 'DESIGN.md', root / 'docs/development.md',
             root / 'docs/employee-workspace-design.md', root / 'docs/workspace-redesign-acceptance.md',
             root / 'app/lib/features/employee/README.md',
             root / 'app/lib/features/employee/DESIGN.md']
for path in documents:
    text = path.read_text()
    assert len(text.splitlines()) <= 300, f'文档超过300行: {path}'
    assert text.count('```') % 2 == 0, f'代码块未闭合: {path}'
    for target in re.findall(r'\]\(([^)]+)\)', text):
        if '://' in target or target.startswith('#'):
            continue
        assert (path.parent / target.split('#')[0]).exists(), f'无效链接: {path}: {target}'
for name in ['milestones.md', 'milestone-2.md', 'ui-redesign.md',
             'local-first-difference-matrix.md', 'p2-acceptance-audit.md']:
    assert any('历史' in line for line in (root / 'docs' / name).read_text().splitlines()[:6]), name
print(f'PASS: {len(documents)}份当前文档及5份历史标记')
