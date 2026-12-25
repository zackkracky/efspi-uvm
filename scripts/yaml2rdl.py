#!/usr/bin/env python3
"""yaml2rdl.py EF_SPI.yaml OUT.rdl: SystemRDL for the register map, input to PeakRDL-uvm.

Registers, fields, widths and reset values come from the vendor YAML. The FIFO, interrupt and
clock-gate registers are not listed there one by one: the YAML gives the two base offsets, the
FIFOs and the flags, and README.md (register table) gives the layout used below.
"""
import sys

import yaml

# Access per register. The spec's mode column says "w" for readable registers too, so it cannot
# be used as is; docs/SPEC_ISSUES.md SI-01 has the reasoning. One line per register, on purpose.
ACCESS = {
    "RXDATA": "ro", "TXDATA": "wo", "CFG": "rw", "CTRL": "rw", "PR": "rw", "STATUS": "ro",
    "LEVEL": "ro", "THRESHOLD": "rw", "FLUSH": "wo",
    "IM": "rw", "MIS": "ro", "RIS": "ro", "IC": "wo", "GCLK": "rw",
}
SW = {"ro": "r", "wo": "w", "rw": "rw"}
FIFO_REGS = (("LEVEL", 0x0), ("THRESHOLD", 0x4), ("FLUSH", 0x8))     # README, FIFO registers
FIFO_STRIDE = 0x10                                                   # RX at fe00, TX at fe10
IRQ_REGS = (("IM", 0x0), ("MIS", 0x4), ("RIS", 0x8), ("IC", 0xC))    # README, Interrupt Flags
GCLK_OFFSET = 0x10                                                   # from irq_reg_offset


def number(value, params):
    """YAML numbers come as ints, parameter names ("CDW") or Verilog literals ("'h2")."""
    if value in params:
        return params[value]
    if isinstance(value, str) and value.startswith("'h"):
        return int(value[2:], 16)
    return int(value)


def reg_rdl(name, offset, kind, fields):
    """One register. fields: (name, lsb, width, reset, description)."""
    sw = SW[ACCESS[kind]]
    hw = "w" if sw == "r" else "r"            # read-only fields are driven by the hardware
    lines = ["  reg {"]
    for fname, lsb, width, reset, desc in fields:
        lines += [
            "    field {",
            f'      desc = "{desc}";',
            f"      sw = {sw}; hw = {hw};",
            f"    }} \\{fname}[{lsb + width - 1}:{lsb}] = {width}'h{reset:x};",   # \\: "level" is reserved
        ]
    lines.append(f"  }} {name} @ 0x{offset:04x};")
    return lines


def convert(spec):
    params = {p["name"]: p["default"] for p in spec["parameters"]}
    regs = []
    for reg in spec["registers"]:
        reset = number(reg.get("init", 0), params)
        if "fields" in reg:
            fields = [(f["name"], f["bit_offset"], f["bit_width"],
                       (reset >> f["bit_offset"]) & ((1 << f["bit_width"]) - 1),
                       f["description"].strip()) for f in reg["fields"]]
        else:                                 # no field list: one field, named like PeakRDL allows
            fields = [("value", 0, number(reg["size"], params), reset, reg["description"].strip())]
        regs.append((reg["offset"], reg["name"], reg["name"], fields))

    for i, fifo in enumerate(spec["fifos"]):
        base = spec["info"]["fifo_reg_offset"] + i * FIFO_STRIDE
        level_w = number(fifo["address_width"], params)
        for kind, offset in FIFO_REGS:
            width = 1 if kind == "FLUSH" else level_w
            fields = [(kind.lower(), 0, width, 0, f"{fifo['name']} {kind.lower()}")]
            regs.append((base + offset, f"{fifo['name']}_{kind}", kind, fields))

    irq = spec["info"]["irq_reg_offset"]
    flags = [(f["name"], i, 1, 0, f["description"]) for i, f in enumerate(spec["flags"])]
    for kind, offset in IRQ_REGS:
        regs.append((irq + offset, kind, kind, flags))
    gclk = [("gclk_enable", 0, 1, 0, "Gated clock enable; 1: enable clock, 0: disable clock")]
    regs.append((irq + GCLK_OFFSET, "GCLK", "GCLK", gclk))

    out = [
        f"// {spec['info']['name']} register map, from EF_SPI.yaml {spec['info']['version']}",
        "addrmap efspi {",
        "  default regwidth = 32;",
        "  default accesswidth = 32;",
        "  littleendian = true;               // docs/TOOL_GAPS.md row 4",
        "",
    ]
    for offset, name, kind, fields in sorted(regs, key=lambda r: r[0]):
        out += reg_rdl(name, offset, kind, fields)
    return "\n".join(out + ["};", ""])


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    with open(sys.argv[1]) as f:
        spec = yaml.safe_load(f)
    with open(sys.argv[2], "w") as f:
        f.write(convert(spec))


if __name__ == "__main__":
    main()
