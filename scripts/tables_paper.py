import re
from tables_common import PAPER
import os


def parse_table(tex_file, label, names=None, ncols=None):
    text = open(os.path.join(PAPER, tex_file)).read()
    body = text[text.index("label{" + label + "}"):]
    body = body[:body.index("\\end{tabular}")]
    out = {}
    for line in body.splitlines():
        m = re.match(r"\s*([\w\\$\^\\ast]+) & (.*?)\\\\", line)
        if m and re.search(r"\d\.\d", line):
            out[m.group(1).replace("\\_", "_").replace("$^\\ast$", "")] = [c.strip() for c in m.group(2).split("&")]
    return out
