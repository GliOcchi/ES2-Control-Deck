"""Verify the exact local reflection contract for possible item override storage."""
import argparse
import json
from pathlib import Path


def inspect(objects):
    variant = objects['/Script/ES2.ESVariant']
    assert variant['properties_size'] == 24 and variant['min_alignment'] == 8
    assert variant['properties'] == [], 'Re-review marshal behavior for this game version'
    assert 'STRUCT_CopyNative' in variant['struct_flags']
    targets = {
        '/Script/ES2.VariantLib:Conv_FloatToESVariant': [('float', 0, 4), ('ReturnValue', 8, 24)],
        '/Script/ES2.VariantLib:ToFloat': [('Variant', 0, 24), ('ReturnValue', 24, 4)],
        '/Script/ES2.Item:SetCustomData': [('ID', 0, 8), ('NewValue', 8, 24), ('bWasNewlyCreated', 32, 1)],
        '/Script/ES2.Item:FindCustomData': [('ID', 0, 8), ('Value_Out', 8, 24), ('ReturnValue', 32, 1)],
    }
    contracts = {}
    for name, expected in targets.items():
        function = objects[name]
        properties = function['properties']
        assert [(p['name'], p['offset'], p['size']) for p in properties] == expected, name
        contracts[name] = {'size': function['properties_size'], 'parameters': [
            {k: p[k] for k in ('name', 'type', 'offset', 'size', 'struct', 'flags') if k in p}
            for p in properties]}
    return {'schema': 1, 'status': 'STATIC_REFLECTION_ONLY_NOT_A_LIVE_STORAGE_TEST',
            'variant': {'size': 24, 'alignment': 8, 'reflected_fields': [],
                        'flags': variant['struct_flags']}, 'functions': contracts}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('jmap', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    result = inspect(json.loads(args.jmap.read_text(encoding='utf-8-sig'))['objects'])
    args.output.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
    print('PASS exact opaque ESVariant and four native storage/conversion signatures; no item writes or runtime ABI claim.')
