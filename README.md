# zigzaghumor.github.io

[![LICENSE](https://img.shields.io/github/license/zigzaghumor/zigzaghumor.github.io?style=flat-square&logo=creative-commons&color=EF9421)](https://github.com/zigzaghumor/zigzaghumor.github.io/blob/master/LICENSE)

Source code for [zhihangzhao.com](https://zhihangzhao.com), built with Jekyll and adapted from [yaoyao-liu/yaoyaoliu-homepage](https://github.com/yaoyao-liu/yaoyaoliu-homepage) / [minimal-light](https://github.com/yaoyao-liu/minimal-light).

### Architecture Boundary

Local bilingual templates and 4px spacing/theme tokens stay isolated under `_includes/local/` and `_sass/local-overrides.scss` so upstream layouts and partials tracked in `_data/upstream.yml` remain low-conflict during syncs.

### Development

```bash
bundle install
bundle exec jekyll serve
```

All parity, upstream-isolation, 4px spacing, and output checks run via `.github/workflows/site-check.yml`.

### Acknowledgements

Thanks to [Yaoyao Liu](https://github.com/yaoyao-liu) for the original Minimal Light theme and homepage template.
