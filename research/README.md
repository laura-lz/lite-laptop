# Research Workspace

This directory is for reproducible notes and small generated outputs that are
safe to commit.

Large or sensitive artifacts should stay out of git:

- IPSW files
- Mounted filesystem copies
- Packet captures
- Signing credentials
- Extracted private framework bundles unless there is a specific reason to
  version them

Use `FINDINGS.md` for summarized results and link to local artifact paths when
the raw output is too large to commit.
