"""Exercise the composed editor against measured native metadata, without the game."""
import json
import runpy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
suite = runpy.run_path(str(ROOT / 'tools/test_unified_editor.py'))
lua, fresh = suite['lua'], suite['fresh']
evidence = json.loads((ROOT / 'validation/LIVE_ATTRIBUTE_RANGES.json').read_text(encoding='utf-8'))
count = 0
for snapshot in evidence['snapshots']:
    for row in snapshot:
        assert row['valid'] and row['modifiers'] == 0 and row['min'] == row['max']
        lua.globals().f = fresh()
        lua.globals().measured = lua.table_from(row)
        lua.execute('''
            f.attr.ItemAttributeID=measured.id
            f.attr.MinValue=measured.min;f.attr.MaxValue=measured.max
            f.attr.Value.BaseValue=measured.base;f.attr.ValuePositionInRange=measured.roll
            local editable,reason=f.describe()
            assert(not editable and reason=='Fixed native range')
            f.open();f.drain()
            assert(not f.find(f.render(),'im_attr_apply1'))
            assert(f.attrCalls()==0 and f.levelCalls()==0)
            assert(f.attr.Value.BaseValue==measured.base)
            assert(f.attr.MinValue==measured.min and f.attr.MaxValue==measured.max)
            assert(f.attr.ValuePositionInRange==measured.roll)
        ''')
        count += 1

# A field can become fixed after the user queues a write. Revalidation must stop
# before SetAttribute, which can mutate BaseValue even when returning false.
lua.globals().f = fresh()
lua.execute('''
    f.open();f.drain();f.fields.im_attr_value1=30
    f.find(f.render(),'im_attr_apply1').onClick()
    f.attr.MinValue=20;f.attr.MaxValue=20
    f.drain()
    assert(f.attrCalls()==0 and f.attr.Value.BaseValue==20)
    assert(f.attr.ValuePositionInRange==.25)
''')
print(f'PASS {count} measured fixed-range attributes and queued range collapse; zero native writes. No engine persistence claim.')
