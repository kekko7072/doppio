---
name: doppio-site
description: Edit, preview or publish the doppio.vezz.io website, including llms.txt, skill.md and the browser demo. Use for any work in site/.
---

# doppio.vezz.io

- `gen.py` is the only source. Never edit `public/`: it is generated.
- Text used twice (title, description, questions) lives once, at the top of `gen.py`.
- Keep status claims true: untested hardware is called untested.

```bash
(cd ../app && flutter build web --release --base-href /app/)   # only if the app changed
python3 gen.py                                                 # needs rsvg-convert
firebase deploy --only hosting --project vezz-io               # owner only
```

After publishing, open `/`, `/app/`, `/llms.txt`, `/skill.md` and `/privacy`.
