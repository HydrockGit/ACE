# Formula Expression Syntax Reference

This document covers how to correctly populate `Formula` objects in `Calculations.cs` so that output renders correctly in both the WPF UI and the exported Word document.

---

## Rendering pipeline

Each `Formula` is displayed in two places:

| Destination | Renderer | Notes |
|-------------|----------|-------|
| WPF UI (Calcs tab) | `WpfMath.Controls.FormulaControl` at Scale 15 | Live, updates on recalc |
| Word export | `WpfMath.TexFormulaParser` → PNG at 100 DPI (Franklin Gothic Book) → embedded image | Via `OutputToODT.cs` `genFormulaeTable()` |

A parse error in the WPF control renders silently (nothing shown). In the Word export it renders as an image reading `"Error in LaTeX string..."`.

---

## Formula class anatomy

```csharp
Formula f = new Formula();
f.Ref        = "EN1992-1-2 §6.1";    // plain text — column 1 of Word table
f.Narrative  = "Axial resistance";    // plain text — header above expressions
f.Expression = new List<string>();    // LaTeX strings — one rendered block per entry
f.Expression.Add(@"N_{Rd} = ...");
f.Status     = CalcStatus.PASS;       // drives row colour in WPF UI
f.Conclusion = "PASS";               // plain text — column 3 of Word table
f.Image      = skBitmap;             // optional SKBitmap (interaction diagrams etc.)
```

### Plain-text fields (`Ref`, `Narrative`, `Conclusion`)

These are rendered as plain `TextBlock` text, **not** LaTeX. Do not use LaTeX commands here — backslashes and braces will appear literally. Special characters such as `%`, `&`, and `°` are fine in these fields.

```csharp
f.Conclusion = "PASS (94.7%)";   // fine — Conclusion is plain text
f.Narrative  = "Check: N/A";     // fine
```

### `CalcStatus` values and WPF row colours

| Value | Colour |
|-------|--------|
| `CalcStatus.PASS` | Green |
| `CalcStatus.JUSTPASS` | Light green |
| `CalcStatus.FAIL` | Red |
| `CalcStatus.JUSTFAIL` | Orange |
| `CalcStatus.NONE` | Black |

---

## Expression strings

Each string in `f.Expression` is parsed as a **LaTeX math expression** (equivalent to being inside `$ ... $`). Use C# verbatim strings (`@"..."`) so backslashes are not consumed by the C# compiler.

### Supported syntax

| Feature | Syntax | Example |
|---------|--------|---------|
| Subscript | `_{...}` | `N_{Ed,fi}`, `f_{cd,fi}` |
| Superscript | `^{...}` | `A_{s}^2`, `^{\circ}C` |
| Greek letters | `\letter` | `\alpha`, `\gamma_c`, `\theta`, `\rho`, `\phi`, `\nu`, `\varepsilon`, `\lambda` |
| Fraction | `\frac{a}{b}` | `\frac{A_s \cdot f_{yk}}{\gamma_s}` |
| Multiplication | `\times` | `b \times h` |
| Delimiters | `\left( \right)` | `\left(\frac{a}{b}\right)` |
| Square root | `\sqrt{...}` | `\sqrt{235 / f_y}` |
| Degree symbol | `^{\circ}` | `\theta = 500^{\circ}C` |
| Overbar | `\bar{...}` | `\bar{\lambda}` |
| Percentage | `\%` | `50\%`, `\rho = 2.1\%` |
| Approximate | `\approx` | `f_{cd} \approx 16.7` |

### Common patterns

```csharp
// Simple value with units
f.Expression.Add(@"N_{Ed} = " + Math.Round(val) + " kN");

// Percentage utilisation — NOTE: use \% not " %"
f.Expression.Add(@"Util = " + Math.Round(util, 1) + @"\%");

// Fraction
f.Expression.Add(@"f_{cd} = \frac{\alpha_{cc} f_{ck}}{\gamma_c} = " + fcd + " MPa");

// Temperature
f.Expression.Add(@"\theta = 500^{\circ}C");

// Multiplication
f.Expression.Add(
    @"A_c = b \times h = " + b + @" \times " + h + @" = " + (b * h) + " mm^2"
);

// Reduced section dimensions
f.Expression.Add(
    @"Reduced section: " + Math.Round(lx) + @" \times " + Math.Round(ly) + " mm"
);

// Complex expression with delimiters
f.Expression.Add(
    @"\phi_{RH} = \left[1 + \left(\frac{1 - RH/100\%}{0.1 \times h_0^{1/3}}\right)\right]"
);
```

---

## Symbols to avoid / escape rules

These characters have special meaning in LaTeX. Using them unescaped causes silent truncation or a parse error.

| Character | Problem | Wrong | Correct |
|-----------|---------|-------|---------|
| `%` | Comment character — silently drops everything after it | `@"Util = " + v + " %"` | `@"Util = " + v + @"\%"` |
| `&` | Table column separator — throws parse exception | `"k_f & n = ..."` | `"k_f, n = ..."` or `\&` |
| `#` | Macro parameter — throws parse exception | `"#bars"` | `"n_{bars}"` |
| `$` | Math-mode delimiter (already in math mode — redundant but may confuse parser) | `"$f_{ck}$"` | `"f_{ck}"` |

### The `%` rule in detail

`%` is the most common mistake. It is a LaTeX **line comment**: everything from `%` to the end of the string is silently ignored by the parser, so the rendered output simply ends there with no error thrown.

```csharp
// WRONG — renders as "Util_{3D,fire} = 87" with no percent sign
f.Expression.Add(@"Util_{3D,fire} = " + Math.Round(util * 100, 1) + " %");

// CORRECT — renders as "Util_{3D,fire} = 87%"
f.Expression.Add(@"Util_{3D,fire} = " + Math.Round(util * 100, 1) + @"\%");
```

The `@` prefix on the `\%` part is important: without it, C# would interpret the backslash as an escape sequence (`\%` is not a valid C# escape, causing a compiler warning or error).

---

## Subscript conventions

Always wrap subscript text in braces, even for a single character, to be safe:

```csharp
// Preferred — always explicit
@"N_{Ed}"     // not @"N_Ed"
@"f_{ck}"     // not @"f_ck"
@"e_{min,fi,x}"
```

Multi-character subscripts without braces (`N_Ed`) will only subscript the first character (`E`), leaving `d` at normal height.

---

## Mixing plain text and math

WpfMath renders everything as math (italic letters, no word spacing). For labelling lines that are purely descriptive, plain ASCII renders acceptably but looks like variable names:

```csharp
// Renders as italic spaced letters — acceptable for short labels
f.Expression.Add(@"Isotherm 500");
f.Expression.Add(@"H" + col.BarDiameter + " bar temperatures:");
```

For longer prose, prefer putting the text in `f.Narrative` (plain TextBlock) and reserving `f.Expression` for equations.
