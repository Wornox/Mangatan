"""Says when each site was asked, from a tcpdump recording of an emulator."""

from scapy.all import DNS, IP, TCP, UDP, PcapReader


def table(path):
    names, flows, start = set(), {}, None
    for packet in PcapReader(path):
        if IP not in packet:
            continue
        start = start or float(packet.time)
        now = float(packet.time) - start
        if UDP in packet and DNS in packet and packet[DNS].qd:
            names.add(packet[DNS].qd[0].qname.rstrip(b"."))
        elif TCP in packet:
            ip, tcp = packet[IP], packet[TCP]
            data = bytes(tcp.payload)
            out = tcp.dport == 443
            key = (ip.dst, tcp.sport) if out else (ip.src, tcp.dport)
            flow = flows.setdefault(key, {"from": now, "site": ip.dst if out else ip.src, "bytes": 0})
            flow["to"] = now
            if out and data[:1] == b"\x16":
                # The longest one, as cdn.example.com also contains example.com.
                found = sorted((n for n in names if n and n in data), key=len)
                if found:
                    flow["site"] = found[-1].decode()
            elif not out:
                flow["bytes"] += len(data)
    lines = [f"{'site':45} asked at   last answer   received"]
    for flow in sorted(flows.values(), key=lambda f: f["from"]):
        lines.append(f"{flow['site']:45} {flow['from']:7.1f} s {flow['to']:9.1f} s {flow['bytes'] / 1000:9.0f} kB")
    return "\n".join(lines)
