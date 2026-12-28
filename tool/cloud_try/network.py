"""Says when each site was first asked and when it last answered, from a
tcpdump recording of an emulator."""

import re

from scapy.all import IP, TCP, PcapReader

# The name in a TLS greeting: the extension's number and sizes, then the name.
NAME = re.compile(rb"\x00\x00..(..)\x00(..)([a-z0-9.-]+\.[a-z]+)", re.DOTALL)


def site_of(greeting):
    for match in NAME.finditer(greeting):
        size = int.from_bytes(match[2], "big")
        if int.from_bytes(match[1], "big") == size + 3 and size <= len(match[3]):
            return match[3][:size].decode()
    return None


def table(path):
    flows, sites, start = {}, {}, None
    for packet in PcapReader(path):
        if IP not in packet or TCP not in packet:
            continue
        start = start or float(packet.time)
        now = float(packet.time) - start
        ip, tcp = packet[IP], packet[TCP]
        data = bytes(tcp.payload)
        if not data:
            continue
        if tcp.dport == 443:
            key = (ip.dst, tcp.sport)
            if key not in flows:
                flows[key] = site_of(data) or ip.dst
                sites.setdefault(flows[key], {"from": now, "to": None, "bytes": 0})
        elif site := sites.get(flows.get((ip.src, tcp.dport))):
            site["to"] = now
            site["bytes"] += len(data)
    lines = [f"{'site':45} first asked   last answer   received"]
    for name, site in sorted(sites.items(), key=lambda s: s[1]["from"]):
        last = f"{site['to']:9.1f} s" if site["to"] is not None else "       none"
        lines.append(f"{name:45} {site['from']:9.1f} s {last} {site['bytes'] / 1000:9.0f} kB")
    return "\n".join(lines)
