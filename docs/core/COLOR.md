# Accent colour

The signature accent is **Pulse**: `#BE00CA` on light, `#F473FF` on dark.

It was picked by scoring every fifth hue of the OKLCH colour space, each at the
strongest colour that stays readable:

| Criterion | Why | Weight |
| --- | --- | --- |
| Distance from the colours for spending, income and warnings, also as seen with each kind of colour blindness | An accent must never look like a gain or a loss | 45% |
| Strength of colour | It has to draw the eye in a small area | 30% |
| Distance from the blues, purples and greens most finance apps use | So that it is recognised as ours | 25% |

Hues 325 to 345 win in 22 of 27 other ways of weighting these. Within them, 325 is the
furthest from red and green. The weights and the list of common finance colours are
judgement, not measurement, and no users were asked.

## Using it

- Only for what can be tapped, what is selected, and the one figure that matters on a
  screen. It stands out because little else has colour.
- Green, red and amber always mean income, spending and a warning.
- Text in the accent needs a contrast of at least 4.5 on every surface. The tests in
  `test/ui_kit/glass/glass_theme_test.dart` check this for every theme.
