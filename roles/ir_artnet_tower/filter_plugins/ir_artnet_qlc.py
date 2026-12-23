"""Describe an ir-artnet cue map (ir_artnet_channels) as QLC+ fixture channels.

    {{ ir_artnet_channels | ir_artnet_qlc_channels }}

returns the fixture's DMX channels in order, each
{'number', 'name', 'group', 'capabilities': [{'min', 'max', 'name'}]},
with capabilities covering 0-255 so QLC+ shows every value. It follows the
daemon's own reading of the config (ir_artnet/controller.py), so the desk's
fixture can't say something different from what the tower does.
"""

from ansible.errors import AnsibleFilterError


def _signal_name(ref):
    # "candles:On" -> "On"
    return str(ref).split(':', 1)[-1]


def _key_range(key):
    text = str(key)
    if '-' in text:
        lo, hi = text.split('-', 1)
        return int(lo), int(hi)
    return int(key), int(key)


def _table_caps(table):
    caps = []
    for key, ref in table.items():
        lo, hi = _key_range(key)
        caps.append({'min': lo, 'max': hi, 'name': _signal_name(ref)})
    return caps


def _fill(caps, gap_name):
    """Sort caps and fill any gap in 0-255 with gap_name."""
    caps = sorted(caps, key=lambda c: c['min'])
    out = []
    nxt = 0
    for cap in caps:
        if cap['min'] < nxt:
            raise AnsibleFilterError(
                'overlapping DMX values at %d (%s)' % (cap['min'], cap['name']))
        if cap['min'] > nxt:
            out.append({'min': nxt, 'max': cap['min'] - 1, 'name': gap_name})
        out.append(cap)
        nxt = cap['max'] + 1
    if nxt <= 255:
        out.append({'min': nxt, 'max': 255, 'name': gap_name})
    return out


def _rate_caps(floor, min_hz, max_hz, label):
    caps = []
    if floor > 0:
        caps.append({'min': 0, 'max': floor - 1, 'name': 'Off'})
    caps.append({'min': floor, 'max': 255,
                 'name': '%s, %g to %g per second' % (label, min_hz, max_hz)})
    return caps


def ir_artnet_qlc_channels(channels):
    found = {}

    def add(number, name, group, caps, gap='No function'):
        number = int(number)
        if number in found:
            raise AnsibleFilterError(
                'DMX channel %d is used twice (%s, %s)'
                % (number, found[number]['name'], name))
        found[number] = {'number': number, 'name': name, 'group': group,
                         'capabilities': _fill(caps, gap)}

    for entry in channels:
        mode = entry.get('mode', 'threshold')
        if mode == 'selector':
            prefix = entry.get('name', 'IR')
            table = _table_caps(entry['table'])
            add(entry['select_channel'], '%s Function' % prefix, 'Effect',
                [{'min': 0, 'max': 0, 'name': 'Idle'}] + table, gap='Idle')
            if entry.get('rate_channel'):
                floor = int(entry.get('floor', 1))
                add(entry['rate_channel'], '%s Rate' % prefix, 'Speed',
                    _rate_caps(floor, float(entry.get('min_hz', 1.0)),
                               float(entry.get('max_hz', 8.0)), 'Send'))
            if entry.get('count_channel'):
                add(entry['count_channel'], '%s Repeat' % prefix, 'Effect',
                    [{'min': 0, 'max': 0, 'name': 'Continuous while selected'},
                     {'min': 1, 'max': 255, 'name': 'Send N times'}])
            if entry.get('go_channel'):
                thr = int(entry.get('go_threshold', 128))
                add(entry['go_channel'], '%s GO' % prefix, 'Effect',
                    [{'min': 0, 'max': thr - 1, 'name': 'Stop'},
                     {'min': thr, 'max': 255, 'name': 'Go (rising edge)'}])
        elif mode == 'window':
            prefix = entry.get('name', 'IR')
            add(entry['select_channel'], '%s Select' % prefix, 'Effect',
                _table_caps(entry['table']), gap='Nothing')
            add(entry['window_channel'], '%s Window' % prefix, 'Maintenance',
                [{'min': 0, 'max': 254,
                  'name': 'Resend for 0 - 25.4 s (tenths of a second)'},
                 {'min': 255, 'max': 255, 'name': 'Resend constantly'}])
        elif mode == 'rate':
            sig = _signal_name(entry['command'])
            add(entry['channel'], sig, 'Effect',
                _rate_caps(int(entry.get('floor', 1)),
                           float(entry.get('min_hz', 0.0)),
                           float(entry.get('max_hz', 8.0)), 'Hold ' + sig))
        elif mode == 'threshold':
            sig = _signal_name(entry['command'])
            thr = int(entry.get('threshold', 128))
            add(entry['channel'], sig, 'Effect',
                [{'min': 0, 'max': thr - 1, 'name': 'Off'},
                 {'min': thr, 'max': 255, 'name': 'Send %s (on rise)' % sig}])
        elif mode == 'index':
            table = _table_caps(entry['table'])
            add(entry['channel'], 'Code', 'Effect', table)
            thr = int(entry.get('go_threshold', 128))
            add(entry['go_channel'], 'GO', 'Effect',
                [{'min': 0, 'max': thr - 1, 'name': 'Stop'},
                 {'min': thr, 'max': 255, 'name': 'Go (rising edge)'}])
        else:
            raise AnsibleFilterError('unknown ir-artnet mode %r' % mode)

    numbers = sorted(found)
    if numbers != list(range(1, len(numbers) + 1)):
        raise AnsibleFilterError(
            'cue map uses DMX channels %s; a QLC+ fixture needs them to run '
            '1..N with no gaps' % numbers)
    return [found[n] for n in numbers]


class FilterModule(object):
    def filters(self):
        return {'ir_artnet_qlc_channels': ir_artnet_qlc_channels}
