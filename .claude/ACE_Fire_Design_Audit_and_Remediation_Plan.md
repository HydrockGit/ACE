# ACE Concrete Column Design — Fire Design Audit & Remediation Plan

**Repository under review:** [`vivid-orange/ACE`](https://github.com/vivid-orange/ACE) — *Advanced Column Engineering*  
**Files inspected:** `ColumnDesignCalcs/Calculations.cs`, `Column.cs`, `TemperatureProfile.cs`  
**Framework:** Magma Works SCaFFOLD (C#, .NET)  
**Standard scope:** UK design practice — BS EN 1992-1-1:2004 + UK NA, BS EN 1992-1-2:2004 + UK NA, PD 6687:2006

---

## Executive Summary

The ACE column design tool implements a rigorous strain-compatibility 3D N–Mₓ–Mᵧ failure surface ("interaction bulb") for normal-temperature ULS, but routes the EN 1992-1-2 simplified fire methods (Annex B.1 — "Isotherm 500" and Annex B.2 — "Zone Method") through three independent component checks (NRfi > NEd,fi; Mₓ,Rfi > Mₓ,Ed,fi; Mᵧ,Rfi > Mᵧ,Ed,fi). This is non-compliant with EN 1992-1-1 Cl 6.1(2)P and Cl 5.8.9, and is **unconservative** for the typical biaxially loaded building column.

The fix is structural rather than algorithmic: the developer has already implemented the correct approach in the "Advanced" path (`UpdateAdvancedFireCheck` → `UpdateFireID` → `CheckIsInsideFireID`), where a fire-reduced 3D failure surface is built from temperature-dependent material properties and the demand point is checked by ray-casting. The two simplified methods need to be re-pointed at the same machinery, with their own section-reduction logic running upstream of the diagram builder.

A secondary recommendation is a "Run all methods" runtime feature: with the underlying machinery unified, ticking a single option causes the calc to loop through all four methods and emit **the complete working narrative for each** — every lookup, partial factor, reduced-section dimension and intermediate value, as separate sections in the same output. The reviewing engineer then has all four method workings side by side on one page for verification, and can see exactly where they diverge. This same machinery doubles as the regression / smoke-test surface for the development suite.

The 0.7×ambient "ηfi simplification" path is **not hard-coded** as initially read — it is offered as a fallback option when the user has not provided an explicit fire load case (visible in `Column.FireLoadNames` exposing both real load cases and the `"0.7*[selected]"` entry). The recommendation is to keep the fallback but improve UI clarity around which mode is in use.

This document records the literature reviewed, the line-by-line code findings, and a phased remediation strategy with pseudocode and validation cases.

---

## 1. Literature Review

### 1.1 Primary normative documents (UK practice, current)

**BS EN 1992-1-1:2004 (+A1:2014) — Eurocode 2 Part 1-1: General rules and rules for buildings**, with the **UK National Annex** to BS EN 1992-1-1:2004 (incorporating National Amendment No. 1).

Clauses governing column design:

| Clause | Subject |
|---|---|
| 5.2 | Geometric imperfections (θ₀ = 1/200 in UK NA) |
| 5.8.2 | When second-order effects must be considered (10% rule) |
| 5.8.3.1 | Slenderness limit λ_lim = 20·A·B·C/√n |
| 5.8.3.2 | Slenderness ratio λ = l₀/i and effective length l₀ |
| 5.8.4 | Effective creep ratio φ_ef |
| 5.8.5 | Methods of analysis (general and simplified) |
| 5.8.7 | Nominal stiffness method |
| 5.8.8 | Nominal curvature method (preferred for isolated members in UK practice) |
| 5.8.9 | Biaxial bending — Eqn 5.39 interaction `(MEdz/MRdz)^a + (MEdy/MRdy)^a ≤ 1` |
| 6.1 | ULS bending and axial force, with minimum eccentricity e₀ = max(h/30, 20mm) at Cl 6.1(4) |
| 9.5 | Detailing of columns (longitudinal As,min/max, transverse links) |

**UK NA-specific values** relevant to columns: αcc = 0.85 (vs CEN-recommended 1.0), γC = 1.5, γS = 1.15, θ₀ = 1/200, Δc_dev = 10mm.

### 1.2 Eurocode 2 — Part 1-2: Structural fire design

**BS EN 1992-1-2:2004** with **UK National Annex**. Cl 1.1.2(1)P establishes that Part 1-2 *only identifies differences from, or supplements to, normal temperature design* — i.e. all of Part 1-1 carries through unless explicitly overridden.

Routes for column fire design:

| Method | Reference | Scope |
|---|---|---|
| Tabulated Method A | Cl 5.3.2, Table 5.2a + Eq 5.7 | Braced, l₀,fi ≤ 3m, e ≤ emax, ≤ 4% reinforcement |
| Tabulated Method B | Cl 5.3.3, Table 5.2b | Broader applicability via e/b and ω inputs |
| Annex C tabulated | Annex C, Tables C.1–C.9 | Slender braced columns, more granular than Method A |
| Isotherm 500°C | Annex B.1 | Section reduced to 500°C contour, full fcd inside, then ULS as ambient |
| Zone Method | Annex B.2 | Section reduced by az from kc,m; full fcd inside; ULS as ambient |
| Annex C extension | Annex C / Cl 4.3 | Slender column buckling in fire |
| Advanced | Cl 4.3, Annex B.3 | Full non-linear strain-compatibility with T-dependent fc(θ), fy(θ), E(θ) |

**UK NA points:**
- Tabular methods (Section 5.3) are limited to **braced** structures. Unbraced columns require PD 6687:2006 Clause 4 guidance.
- Informative Annexes A, B, C, D and E are accepted in the UK.
- ηfi: simplification value 0.7 may be used per Cl 2.4.2(2) Note 2; strict approach is Eqs 2.5/2.5a/2.5b.

### 1.3 PD 6687:2006 — Background paper to UK National Annexes

Provides non-contradictory complementary information (NCCI) to the UK NAs of Parts 1-1 and 1-2. Specifically relevant to columns:

- Interpretation of column design moments under EC2 Cl 5.8.
- An alternative Annex J (the EN 1992-1-1 informative Annex J on slab detailing was not adopted in the UK; PD 6687 substitutes).
- Clause 4 covers fire design of unbraced columns — the route required when EN 1992-1-2 Section 5.3 (braced-only) does not apply.

### 1.4 IStructE and Concrete Centre practitioner guidance

**IStructE Manual for the design of concrete building structures to Eurocode 2** ("EC2 Green Book"). Currently aligned with the 2004 EC2; the Institution states it is expected to remain current until at least 2028. Section 6 covers column design, with simplified charts and the biaxial interaction check explicit.

**Concrete Centre — *How to Design Concrete Structures using Eurocode 2*** (CCIP-060, 2nd edition February 2018, revised January 2022). The columns chapter (originally Moss & Brooker, 2006) and the structural fire design chapter (Fraser & Jones, 2009) are the day-to-day office references for UK practice. Worked examples include Method A tables and biaxial interaction with the EC2 exponent `a`.

**Concrete Centre — *Concrete Buildings Scheme Design Manual to EC2*** (CCIP-051, "yellow book", Brooker 2009 + 2010 amendment) for scheme-level sizing.

**Concrete Centre — *Economic Concrete Frame Elements*** (Goodchild et al., 2009) for initial column sizing.

### 1.5 fib Model Code 2010 and 2020

**fib Model Code 2010** (published 2013) — Section 7.3 ULS, Section 7.5.1 fire design. M–N interaction handled by strain compatibility with the same exponent-style biaxial interaction as EC2.

**fib Model Code 2020** (published 2024) — single code dealing with both new and existing concrete structures. Performance-based approach. Has informed the second generation of EC2.

### 1.6 Second generation Eurocode 2 (BS EN 1992-1-1/2:2023)

Published by BSI on 30 November 2023; first generation Eurocodes withdrawn 30 March 2028.

For column design and fire, key changes in the 2023 documents:
- Concrete classes extended to C100, reinforcement to B700, prestressing to Y2060, stainless steel covered.
- BS EN 1992-1-2:2023 reorganised: Sections 4 (basis), 5 (materials), 6 (tabulated data), 7 (simplified methods), 8 (advanced), 9 (detailing), **10 (spalling — now its own section)**, with **Annex D dedicated to slender columns** and Annex E giving additional tabulated data for walls.

UK National Annexes to the 2023 documents are still in development at the time of this audit.

### 1.7 Research findings on simplified methods (validation context)

Peer-reviewed validation work on Annex B.1 vs B.2:

- The Isotherm 500°C method has been shown to be **unconservative for compression-dominated columns** with small eccentricity, and for high-strength concrete (HSC). Multiple papers report that for compressed elements with small N eccentricity, B.1 may overestimate fire load-bearing capacity.
- The **Zone Method (B.2) is more accurate and safer** for columns. Validation against fire tests at Ottawa (NRC), Braunschweig (TUBr), Liège (ULg) and Ghent shows the zone method aligns better with experiment than B.1 for column-type loading.
- Method A (Cl 5.3.2 tabulated) is broadly safe within its limits of application but not outside them — the limits are normative.

These findings inform the remediation strategy (see §3): even with a correct interaction-surface check, Annex B.1 retains known accuracy issues and should not be the default for compression-dominated cases.

### 1.8 Critical principles for column M–N–M interaction

For *any* column under *any* design situation (ambient or fire), the resistance check must be a coupled M–N(–M) check, not three independent inequalities:

1. **Cl 6.1(2)P** of BS EN 1992-1-1 is a Principle (P): *"The design resistance and the applied internal forces should be calculated taking into account combined effects of bending moment and axial force."*
2. **Cl 5.8.9(4)** gives the explicit biaxial interaction expression `(MEdz/MRdz)^a + (MEdy/MRdy)^a ≤ 1.0`, with the uniaxial moment resistances *evaluated at the design NEd*, not at zero N.
3. **Cl 5.8.9(2)** allows separate-axis design only when slenderness in both directions is similar AND one moment dominates by more than 5:1 (Eq 5.38b). Even then, M–N interaction in each plane must be respected.

The geometry of the failure envelope is such that three independent checks define a *bounding box* around the actual surface, and for typical biaxial demand at moderate-to-high axial utilisation the gap between "all components OK" and "actually outside the surface" is large — typically 30–50% but can exceed 100% for compression-dominated biaxial demand. This direction of error is unsafe (the software passes designs that the code does not).

In fire, because the section is geometrically reduced and reinforcement is asymmetrically degraded, the failure envelope shrinks and reshapes — making the three-component shortcut even less defensible than at ambient.

---

## 2. Code Review — vivid-orange/ACE

### 2.1 Architecture overview

The codebase is structurally sound. Key components:

| Component | File | Role |
|---|---|---|
| `Calculations` | Calculations.cs | SCaFFOLD calc entry point, orchestration, fire branches |
| `Column` | Column.cs | Geometry, materials, interaction diagrams, utilisation, fire diagram |
| `TemperatureProfile` | TemperatureProfile.cs | Finite-difference solver for in-section temperatures |
| `Diagram` (external — InteractionDiagram3D namespace) | — | 3D failure surface generator from `composites` (concrete sections + rebars) |

### 2.2 What works correctly

The following are *working* and form the template for fixing what does not:

**Ambient ULS — fully compliant:**
- `Column.GetInteractionDiagram()` builds a 3D failure surface by passing concrete contour + rebars (each as `Composite`) into the `Diagram` constructor.
- `Column.isInsideCapacity()` → `isInsideInteractionDiagram()` does ray-casting from a far point through the demand point; counts intersections with triangular faces; odd count means inside. Standard 3D point-in-polyhedron check.
- `Column.GetUtilisation()` computes radial utilisation `Util3D` (and per-axis Util) by ray-casting from origin through demand point and finding intersection distance ratio.
- `UpdateSecondOrderCheck()` correctly applies Cl 5.8.3 slenderness limit and Cl 5.8.8 nominal curvature method, and the design moment includes minimum eccentricity per Cl 6.1(4) and imperfection per Cl 5.2.

**Fire — Advanced path is correctly implemented:**
- `UpdateAdvancedFireCheck()` calls `UpdateFireID()` which:
  - Discretises the section into temperature-zone concrete contours (`TP.ContourPts`), each with its own `cd.k * 0.85 * fc / 1.5` reduced design strength and ε_c1 / ε_cu1 from `ConcreteData`.
  - Creates each rebar with its own `kf * fy / 1.15` (force) and `kE * E` (stiffness) reduction based on `GetRebarTemp()`.
  - Passes the composites into the same `Diagram(composites, c.DiagramDisc)` builder as the ambient case.
- `CheckIsInsideFireID()` calls the same `isInsideInteractionDiagram()` engine with `firecheck: true` (which uses `FireLoad` instead of `SelectedLoad`).
- `Get2DMaps()` includes `GetFireMxMyMap`, `GetFireMxNMap`, `GetFireMyNMap` — fire-diagram slices are already implemented.

**Temperature profile solver:**
- `TemperatureProfile` integrates the 2D heat equation with EN 1992-1-2 §3.3 thermal properties (λ(θ), ρ(θ), c(θ) embedded in `GetA`/`GetB`), Stefan-Boltzmann radiation BC with emissivity 0.7, convection coefficient 25 W/m²K — consistent with EN 1991-1-2 thermal action models.
- Standard ISO 834 fire curve and hydrocarbon curve both supported.
- Marching-squares contour extraction at 25, 100, 200, 300, …, 1100 °C levels (`GetContours`).

### 2.3 Critical findings

#### Finding 1 — Component-only check in Isotherm 500 (HIGH)

**Location:** `Calculations.cs`, `CheckFireIsotherm500_Rectangular()`, the final assignment to `res`.

**Code:**
```csharp
bool res = (NRfi > col.FireLoad.P 
         && Mx   > col.FireLoad.MEdx 
         && My   > col.FireLoad.MEdy);
```

**Issue:** Three independent scalar checks against axial squash and uniaxial moment capacities. No M–N coupling, no biaxial M–M coupling, no failure-surface generation for the reduced section. Violates BS EN 1992-1-1 Cl 6.1(2)P and Cl 5.8.9(4).

**Direction of error:** Unconservative. Component checks circumscribe the actual envelope in (N, Mₓ, Mᵧ) space. Heavily-loaded biaxially-bent columns can pass the three-component check while sitting outside the actual failure surface.

**Fix:** Route through the same 3D diagram-based check as the Advanced path. See §3.

#### Finding 2 — Component-only check in Zone Method (HIGH)

**Location:** `Calculations.cs`, `CheckFireZoneMethod_Rectangular()`, identical pattern.

**Code:** Same `res = (NRfi > … && Mx > … && My > …)` pattern as Finding 1.

**Issue:** Identical to Finding 1. Same EC2 violations, same direction of error.

**Fix:** Same as Finding 1.

#### Finding 3 — Mₓ / Mᵧ formula has a non-physical second term (HIGH)

**Location:** `CheckFireIsotherm500_Rectangular()` and `CheckFireZoneMethod_Rectangular()`.

**Code:**
```csharp
Mx = As1Fsd * Math.Abs(yy - (col.LY / 2 - X / 2)) 
   + As1Fsd * (col.LY - 2 * yy);
```

**Analysis:** With `yy = cover_eq - LY/2` (negative — position of bottom row of bars in column-centred coordinates), the first term is recognisable: bottom-row tension force × lever arm to compression-block centroid. The second term `As1Fsd * (LY - 2*yy)` is non-physical — a tension force times approximately twice the section depth.

**Worked example** (LY = 350, cover_eq = 50, so yy = -125):
- Correct symmetric tension/compression couple ≈ As1Fsd × (LY - 2·cover_eq) = As1Fsd × 250 mm
- Code first term ≈ As1Fsd × |(-125) - (175 - X/2)| ≈ As1Fsd × 300 mm (modest over)
- Code second term = As1Fsd × (350 - 2×(-125)) = As1Fsd × **600 mm** (more than double)
- Code total ≈ As1Fsd × 900 mm vs correct ≈ 250 mm → moment overstated ~3.5×

**Direction of error:** Unconservative.

**Fix:** Becomes moot once Finding 1/2 is resolved — the strain-compatibility integrator computes moments from first principles.

#### Finding 4 — Inconsistent partial factor application in Iso500 (MEDIUM)

**Location:** `CheckFireIsotherm500_Rectangular()`.

**Code:**
```csharp
// Axial uses fyd = fyk / γs
NRfi += area * col.SteelGrade.Fy / 1.15 * 1e3 * sd.kf;

// Moment uses fyk (no /1.15)
As1Fsd += As * col.SteelGrade.Fy * steelData.First(s => s.Temp == temp).kf;

// X-block uses fck (no αcc, no /γc)
double X = As1Fsd / (col.LX - 2 * dX) / col.ConcreteGrade.Fc;
```

**Issue:** Within a single resistance calculation, axial uses design strengths (fyd) but moment uses characteristic (fyk). The X-block depth uses fck instead of fcd = αcc·fck/γc.

**Note:** The Zone Method version is consistent — uses `/gs` for the moment and `acc * fc / gc` for X. So this is an Iso500-specific bug.

**Direction of error:** Mixed but net unconservative on moment capacity (~15% overstatement on the steel side).

**Fix:** Becomes moot once Finding 1/2 is resolved.

#### Finding 5 — No fire utilisation scalar (MEDIUM, UX/reporting)

**Issue:** Ambient path returns `Util3D` (a percentage utilisation against the failure surface) via `GetUtilisation()`. Fire path returns only `bool FireCheck`. Even when Advanced is used and the fire diagram is built correctly, users see only pass/fail — no margin information, no comparable headline number for reporting.

**Direction of error:** Not a safety issue; affects design decision-making and reporting clarity.

**Fix:** Add `Column.GetFireUtilisation()` parallel to `GetUtilisation()`, ray-casting against `fireDiagramFaces` from the origin through `FireLoad`. Surface as `Util3D_Fire` output.

#### Finding 6 — ηfi = 0.7 fallback when no explicit fire load case provided (LOW–MEDIUM)

**Location:** `Calculations.UpdateCalc()`, `Column.FireLoadNames`, fire branches.

**Behaviour:** Per `Column.FireLoadNames`, the FireLoad selector exposes the user's defined load cases plus a fallback option `"0.7*[selected]"`. When the user picks a real fire load case from the list, the software uses it directly. The 0.7-factored entry is the fallback when no explicit fire case has been provided. So this is **not hard-coded** — it is a sensible default consistent with the EN 1992-1-2 Cl 2.4.2(2) Note 2 simplification (`ηfi = 0.7`).

**Issue:** The fallback is correct in spirit but worth a few targeted improvements:

1. The fallback applies the 0.7 factor whether the load mix supports it or not. Cl 2.4.2(2) Note 2 is an explicit simplification of Eqs 2.5 / 2.5a / 2.5b — for permanent-load-dominated columns 0.7 is conservative, for variable-dominated columns (transfer columns, plant rooms) it can be unconservative.
2. The UI does not currently signal that the user is on the fallback rather than a defined case — a junior engineer might assume the fire case has been computed rigorously.
3. The fallback is also used inside the `allLoads = true` paths (`CheckFireZoneMethod(allLoads)`, `CheckFireIsotherm500(allLoads)`, `CheckFireDesignTable(allLoads)`) where it overwrites `Column.FireLoad` with `0.7 × each ambient load` mid-loop — defensible but should be documented.

**Direction of error:** Conservative for the typical case, unconservative for variable-dominated cases. Mostly fine in practice; worth tightening for rigour.

**Fix:**
- Keep the existing fallback. Make the UI flag clearly which mode the calculation is using ("user-defined fire case" vs "0.7 × selected (Cl 2.4.2 simplification)").
- Optionally add Qk1 / Gk fields so that, when the fallback is selected, the actual ηfi can be computed per Eq 2.5 instead of using 0.7 — and warn the user if 0.7 is materially different from Eq 2.5 for their load mix.
- The user's right answer is to define an explicit fire load case from their analysis; the 0.7 fallback should be the documented "if you must" option.

#### Finding 7 — Method A no validity-envelope checks (MEDIUM)

**Location:** `CheckFireDesignTable()`.

**Issue:** EC2 Cl 5.3.2 limits Method A to:
- Braced columns (UK NA explicit limitation; unbraced needs PD 6687 Cl 4)
- l₀,fi ≤ 3 m
- First-order eccentricity e ≤ emax (typically 0.15h or 100mm)
- Reinforcement ≤ 4% Ac

The code checks **none** of these and applies Method A regardless.

**Direction of error:** Unconservative for any column outside the envelope.

**Fix:** Add validity guards. Either return a fail with a clear message ("Method A not applicable, use Annex B / Advanced"), or fall through to a different method automatically.

#### Finding 8 — Minimum eccentricity not re-applied to fire-reduced section (LOW–MEDIUM)

**Location:** `Column.GetDesignMoments()` applies Mmin = NEd × max(h/30, 20mm) at ambient. Fire moments are then taken as 0.7 × ambient moments.

**Issue:** Strictly, Mmin in fire should reference the *reduced* section dimension h_fi (not h), and the imperfection eccentricity ei = l0/400 should be added to the fire moment independently (it's a physical reality, not a load action that scales with η).

**Direction of error:** Usually conservative because ambient h > h_fi gives a larger Mmin that gets carried through, but not in all configurations.

**Fix:** Recompute fire moments explicitly with the fire-situation eccentricity floor when the reduced section is built.

#### Finding 9 — Minor / housekeeping (LOW)

- `Column.GetInteractionDiagram()` computes `fc_steel = Math.Min(0.00175 * SteelGrade.E * 1E3, SteelGrade.Fy / 1.15)` but never uses it. Looks like an abandoned strain-limit treatment.
- Effective length default `EffectiveLength = 0.7` assumes near-pinned-fixed bracing; UK office practice often defaults to 0.85 for nominally fixed connections that aren't truly rigid.
- `CheckFireIsotherm500_Rectangular` is labelled `EN1992-1-2 ANNEX B.2` in the formula narrative — should be `B.1` (and the Zone Method should be `B.2`). Cosmetic but confusing.

### 2.4 Severity matrix

| # | Finding | Severity | EC2 compliance | Direction of error | Fixed by |
|---|---|---|---|---|---|
| 1 | Iso500 component-only check | High | Non-compliant | Unconservative | Phase 1 |
| 2 | Zone component-only check | High | Non-compliant | Unconservative | Phase 1 |
| 3 | Mₓ formula bug | High | Non-compliant | Unconservative | Phase 1 (subsumed) |
| 4 | Iso500 partial factor inconsistency | Medium | Non-compliant | Unconservative ~15% | Phase 1 (subsumed) |
| 5 | No fire utilisation scalar | Medium | Compliant (UX) | n/a | Phase 3 |
| 6 | ηfi = 0.7 fallback (when no explicit fire case provided) | Low–Medium | Permitted simplification | Either direction | Phase 3 |
| 7 | Method A no validity guards | Medium | Non-compliant outside envelope | Unconservative | Phase 4 |
| 8 | Mmin not re-applied for fire | Low–Medium | Borderline | Usually conservative | Phase 2 |
| 9 | Minor / housekeeping | Low | Compliant | n/a | Phase 5 |

---

## 3. Remediation Strategy

### 3.1 Guiding principles

1. **Reuse the working Advanced template.** The architecture is already correct; only the simplified methods need to be re-pointed.
2. **Minimal disruption to ambient code path.** No changes to `GetInteractionDiagram()`, `isInsideInteractionDiagram()`, `GetUtilisation()`, `UpdateSecondOrderCheck()`. Ambient is compliant and shouldn't be touched.
3. **Preserve the public UI.** Users still pick "Table", "Isotherm 500", "Zone method" or "Advanced" from the same dropdown; behaviour underneath improves.
4. **Backwards-compatible reporting.** All existing `Formula` outputs and narratives kept; new utilisation outputs added rather than replacing booleans.
5. **Test before merge.** Cross-method consistency benchmarks plus published-test validation must be in place before the simplified branches go live.

### 3.2 Proposed architecture change

Introduce a single helper method that builds the fire-reduced 3D failure surface for any of the simplified methods, parameterised by the section-reduction strategy:

```
                  ┌────────────────────────────────┐
                  │  UpdateFireDesign()            │
                  │  switch (FireDesignMethod)     │
                  └─────┬──────────────────────────┘
                        │
        ┌───────────────┼────────────────┬─────────────────┐
        ▼               ▼                ▼                 ▼
   CheckTable    CheckIso500_v2    CheckZone_v2    UpdateAdvancedFireCheck
   (validity     (build reduced    (build az-       (existing — works)
    guards +     section,          reduced section,
    tabular      route to common   route to common
    lookup)     diagram check)     diagram check)
                        │                │                 │
                        └────────────────┴─────────────────┘
                                         │
                                         ▼
                        ┌──────────────────────────────────┐
                        │ BuildFireDiagram(reduction args) │
                        │   ↓ creates composites           │
                        │   ↓ calls Diagram(composites,    │
                        │            DiagramDisc)          │
                        │   stores in fireDiagramFaces /   │
                        │              fireDiagramVertices │
                        └──────────────────────────────────┘
                                         │
                                         ▼
                        ┌──────────────────────────────────┐
                        │ CheckIsInsideFireID()            │
                        │  (existing — ray-casts FireLoad) │
                        └──────────────────────────────────┘
                                         │
                                         ▼
                        ┌──────────────────────────────────┐
                        │ GetFireUtilisation() — NEW       │
                        │   (parallel to GetUtilisation)   │
                        └──────────────────────────────────┘
```

### 3.3 Phased plan

#### Phase 1 — Critical fix: route Iso500 and Zone through the diagram check

**Goal:** Replace the component checks in `CheckFireIsotherm500_Rectangular` and `CheckFireZoneMethod_Rectangular` with full 3D failure-surface checks.

**Tasks:**

1. Refactor `UpdateFireID()` into two stages:
   - `BuildFireComposites(reductionStrategy)` returning `List<Composite>`. The reduction strategy encodes how the concrete contours are produced and which strength factors apply.
   - The existing `Diagram(composites, DiagramDisc)` call, storing into `fireDiagramFaces`/`Vertices`.
2. Define three reduction strategies:
   - `AdvancedReduction`: existing logic — full temperature-zone discretisation with per-zone reduced fc, per-bar reduced fy and E.
   - `Iso500Reduction`: single-zone reduced rectangle (LX − 2·dX) × (LY − 2·dY) at full ambient fcd, plus all rebars at kf-reduced fy (and unchanged E or kE-reduced — TBD; Annex B.1 itself is silent on E so Advanced-style kE reduction is consistent).
   - `ZoneReduction`: single-zone reduced rectangle (LX − 2·az) × (LY − 2·az) at full ambient fcd (kc,m embedded in az), plus rebars at kf-reduced fy.
3. Re-point `CheckFireIsotherm500_Rectangular` and `CheckFireZoneMethod_Rectangular` to call `BuildFireComposites(Iso500Reduction)` / `BuildFireComposites(ZoneReduction)`, then `CheckIsInsideFireID()`.
4. Replace the formula narratives to report (a) the section-reduction parameters (dX, dY for Iso500; az, kc,m for Zone), (b) the fire utilisation, and (c) a pass/fail.

**Acceptance:** All four methods (Table / Iso500 / Zone / Advanced) on the same input column give utilisations within an expected band — Table strict ≥ Iso500 ≈ Zone ≤ Advanced (if Advanced is more rigorous, it should permit higher utilisations). Cross-method consistency tests pass.

#### Phase 2 — Mathematical hygiene

**Goal:** Eliminate residual maths bugs.

**Tasks:**

1. Remove the broken Mₓ/Mᵧ formulas in B.1/B.2 (they become unreachable code after Phase 1 — the strain-compatibility integrator computes moments from first principles).
2. Re-apply minimum eccentricity for the fire situation: when building the FireLoad, compute Mmin,fi = NEd,fi × max(h_fi/30, 20mm) using the *reduced* section dimension h_fi, and add ei = l0/400 (unchanged in fire) explicitly. Currently piggy-backs on the ambient Mmin, which uses h not h_fi.
3. Audit partial factor application across all three reduction strategies for consistency. fyd everywhere on the steel side; fcd everywhere on concrete. Verify against the existing Advanced path which does this correctly.

**Acceptance:** Cross-method residual differences attributable only to the methods themselves, not to coding inconsistencies.

#### Phase 3 — Reporting, ηfi clarity, and "Compare All Methods" view

**Goal:** Bring fire reporting up to ambient parity, clarify the ηfi fallback path, and expose a comparison view that runs all four methods at once on the same input.

**Tasks:**

1. Add `Column.GetFireUtilisation()` parallel to `GetUtilisation()`. Ray-cast from origin through (FireLoad.MEdx, FireLoad.MEdy, −FireLoad.P), find intersection with `fireDiagramFaces`, return ratio. Store as `Util3D_Fire`.
2. Add `CapacityCheckO_Fire` output to surface this in the SCaFFOLD calc UI alongside the boolean `FireCheck`.
3. **ηfi fallback clarity (no behaviour change for explicit cases):**
   - When the user has selected a defined fire load case, use it as-is — no further factoring (current behaviour, retained).
   - When the user has selected the `"0.7*[selected]"` fallback, surface a clear note in the report narrative that the simplification of Cl 2.4.2(2) Note 2 is being used rather than an explicit fire combination.
   - Optionally add Qk1 / Gk inputs so that, when the fallback is selected, the actual ηfi can be computed per Eq 2.5 instead of 0.7 — falling back to 0.7 only if those inputs aren't supplied. Warn if the computed ηfi differs materially from 0.7 (e.g. > ±0.05).
4. **"Run all methods" check feature (new — see §3.4 pseudocode):**
   - Add an optional `RunAllMethods` CalcBool input. When set, the calc loops through Table, Iso500, Zone Method and Advanced in turn and emits the **full expression / calculation narrative for each method** — exactly the same `Formula` objects each method already produces in single-method mode, just for all four in sequence with a section heading per method.
   - The engineer chosen to check the design then has all four workings on one page: the lookup tables and `μfi` from Method A, the `dX/dY` and reduced-section squash from Iso500, the `kc,m / az` zone reduction from Zone Method, and the `Util3D_Fire` from Advanced — each with its full set of intermediate values, partial factors, lookups and pass/fail.
   - This is the natural verification format. A reviewer can compare the working line-by-line across methods and see exactly where they diverge — in inputs, partial factors, reduced-section dimensions, or the final interaction check.
   - The chosen method (per `Column.FireDesignMethod`) is still flagged as the *governing* check; the others are presented as supporting working.
   - Doubles as a regression / smoke-test surface during development — the cross-method consistency tests in §3.5 run the same `RunAllFireMethods()` routine in batch.

**Acceptance:**
- Fire and ambient checks produce comparable utilisation outputs in the report.
- ηfi fallback is clearly labelled in narratives.
- With `RunAllMethods = true`, the calc output contains four complete method narratives (each as its own block with all intermediate calculations preserved) so a reviewing engineer can verify every step in every method on one page.

#### Phase 4 — Method A validity envelope

**Goal:** Stop Method A passing designs outside its scope.

**Tasks:**

1. Add a Braced/Unbraced flag to the `Column` object (default Braced = true). If Unbraced and FireDesignMethod == Table, return fail with message and recommendation to use Annex B / Advanced or follow PD 6687 Cl 4.
2. Add validity checks in `CheckFireDesignTable`:
   - l₀,fi ≤ 3 m (where l₀,fi is the effective length in fire — typically 0.5·l for braced internal columns per Cl 5.3.2(2), 0.7·l for top storey)
   - First-order eccentricity e₀,fi ≤ emax — the value is country-defined, NDP, recommended emax = 0.15h or 100mm. Use the UK NA value.
   - As/Ac ≤ 4%
3. Where Method A doesn't apply, surface a clear message rather than silently passing or quietly running it anyway.

**Acceptance:** Negative tests where Method A is incorrectly invoked are caught with actionable error messages.

#### Phase 5 — Housekeeping

1. Fix mislabelled clause references (Iso500 narrative says Annex B.2 — should be B.1; Zone narrative should be B.2).
2. Remove unused `fc_steel` calculation.
3. Document EffectiveLength default and provide UK-practice guidance in the input helper text.
4. Add unit tests covering the reduction strategies independently of the diagram engine.

### 3.4 Pseudocode

The core refactor in C# pseudocode (sketch — not production):

```csharp
// New: section reduction strategy as a delegate / interface
public interface ISectionReduction
{
    // Returns the reduced concrete contours (each at its own kc factor)
    // plus the per-bar temperatures
    (List<Contour> reducedConcrete, Dictionary<MWPoint2D, double> barTemps)
        Reduce(Column col);
}

public class Iso500Reduction : ISectionReduction
{
    public (List<Contour>, Dictionary<MWPoint2D, double>) Reduce(Column col)
    {
        col.UpdateTP();   // builds temperature profile for col.R
        col.TP.GetContours(col.R, col.Shape.ToString(), col);

        // Find the 500°C isotherm
        var iso500 = col.TP.ContourPts.First(c => c.Level == 500);

        // Build the reduced rectangle as a single contour at kc = 1.0
        // (Annex B.1 keeps full fck inside the 500°C isotherm)
        double dX = MinDistanceFromContourToFace(iso500, col, axis: 'X');
        double dY = MinDistanceFromContourToFace(iso500, col, axis: 'Y');
        var reducedContour = new Contour
        {
            Points = RectangleContour(col.LX - 2*dX, col.LY - 2*dY, centred: true),
            Level = 20  // ambient — full strength
        };

        // Per-bar temperatures from the existing thermal map
        var barTemps = col.RebarsPos.ToDictionary(
            p => p,
            p => col.GetRebarTemp(p)
        );

        return (new List<Contour> { reducedContour }, barTemps);
    }
}

public class ZoneReduction : ISectionReduction
{
    public (List<Contour>, Dictionary<MWPoint2D, double>) Reduce(Column col)
    {
        col.UpdateTP();
        col.TP.GetContours(col.R, col.Shape.ToString(), col);

        // Compute az per Annex B.2 Eq B.13 / B.14
        // (existing CheckFireZoneMethod_Rectangular has the formula — extract it)
        const int nDiv = 5;
        double w = Math.Min(col.LX, col.LY) / 2.0;
        double e = w / nDiv;
        double sumK = 0;
        for (int i = 0; i < nDiv; i++)
        {
            var samplePt = SamplePoint(col, i, e);  // along the centre line
            double temp = col.getTemp(samplePt);
            sumK += KcAt(temp);  // kc(θ) from concreteData
        }
        double kcm = (1 - 0.2 / nDiv) / nDiv * sumK;
        double kctm = KcAt(col.getTemp(new MWPoint2D(0, 0)));
        double az = w * (1 - Math.Pow(kcm / kctm, 1.3));

        // Reduced rectangle at full fcd (kc,m embedded in az)
        var reducedContour = new Contour
        {
            Points = RectangleContour(col.LX - 2*az, col.LY - 2*az, centred: true),
            Level = 20
        };

        var barTemps = col.RebarsPos.ToDictionary(
            p => p, p => col.GetRebarTemp(p)
        );

        return (new List<Contour> { reducedContour }, barTemps);
    }
}

public class AdvancedReduction : ISectionReduction
{
    public (List<Contour>, Dictionary<MWPoint2D, double>) Reduce(Column col)
    {
        col.UpdateTP();
        col.TP.GetContours(col.R, col.Shape.ToString(), col);

        // Use all the temperature-zoned contours from the thermal solver
        var reducedContours = col.TP.ContourPts.ToList();

        var barTemps = col.RebarsPos.ToDictionary(
            p => p, p => col.GetRebarTemp(p)
        );

        return (reducedContours, barTemps);
    }
}

// Single fire-diagram builder, replaces the three duplicated paths
public void BuildFireDiagram(Column col, ISectionReduction strategy)
{
    var (reducedContours, barTemps) = strategy.Reduce(col);

    var composites = new List<Composite>();

    // Concrete sections — each contour at its own kc(θ)
    foreach (var contour in reducedContours)
    {
        var cd = concreteData.First(x => x.Temp == contour.Level);
        var concrete = new Material(
            $"{col.ConcreteGrade.Name}_{contour.Level}",
            MatYpe.Concrete,
            cd.k * 0.85 * col.ConcreteGrade.Fc / 1.5,  // kc · fcd
            0,
            col.ConcreteGrade.E,
            epsMax: cd.Ec1,
            epsMax2: cd.Ecu1,
            dens: cd.density);
        composites.Add(new ConcreteSection(contour.Points, concrete));
    }

    // Rebars — each at kf(θ)·fyd and kE(θ)·E
    foreach (var (pos, temp) in barTemps)
    {
        var sd = steelData.First(s => s.Temp == temp);
        var steel = new Material(
            col.SteelGrade.Name,
            MatYpe.Steel,
            sd.kf * col.SteelGrade.Fy / 1.15,
            sd.kf * col.SteelGrade.Fy / 1.15,
            sd.kE * col.SteelGrade.E);
        composites.Add(new Rebar(
            MWPoint2D.Point2DByCoordinates(pos.X, pos.Y),
            Math.PI * Math.Pow(col.BarDiameter / 2.0, 2),
            steel));
    }

    // Build the 3D failure surface — same engine as ambient
    var d = new Diagram(composites, col.DiagramDisc);
    col.fireDiagramFaces    = d.faces;
    col.fireDiagramVertices = d.vertices;
}

// Refactored entry point for fire design
public bool UpdateFireDesign()
{
    // Pre-flight: enforce minimum eccentricity for the reduced section
    ApplyMinEccentricityToFireLoad(Column);

    Formula f = new Formula { Narrative = "Fire design check", Expression = new() };

    bool res;
    switch (Column.FireDesignMethod)
    {
        case FDesignMethod.Table:
            // Phase 4 — validity guards added
            if (!IsMethodAApplicable(Column, out string reason))
            {
                f.Conclusion = $"FAIL — Method A not applicable: {reason}";
                f.Status = CalcStatus.FAIL;
                res = false;
            }
            else
            {
                f.Ref = "EN1992-1-2 5.3.2";
                res = CheckFireDesignTable(ref f);
            }
            break;

        case FDesignMethod.Isotherm_500:
            f.Ref = "EN1992-1-2 Annex B.1";
            BuildFireDiagram(Column, new Iso500Reduction());
            res = Column.CheckIsInsideFireID();
            Column.GetFireUtilisation();   // Phase 3 — sets Util3D_Fire
            PopulateFireFormula(f, Column, "Isotherm 500");
            break;

        case FDesignMethod.Zone_Method:
            f.Ref = "EN1992-1-2 Annex B.2";
            BuildFireDiagram(Column, new ZoneReduction());
            res = Column.CheckIsInsideFireID();
            Column.GetFireUtilisation();
            PopulateFireFormula(f, Column, "Zone Method");
            break;

        case FDesignMethod.Advanced:
            f.Ref = "EN1992-1-2 §4.3 (Advanced)";
            BuildFireDiagram(Column, new AdvancedReduction());
            res = Column.CheckIsInsideFireID();
            Column.GetFireUtilisation();
            PopulateFireFormula(f, Column, "Advanced");
            break;
    }

    Expressions.Insert(0, f);
    return res;
}

// New utilisation routine — parallel to GetUtilisation()
public void GetFireUtilisation()
{
    if (fireDiagramFaces == null || fireDiagramFaces.Count == 0) { Util3D_Fire = -1; return; }

    var demand = new MWPoint3D(FireLoad.MEdx, FireLoad.MEdy, -FireLoad.P);
    var origin = new MWPoint3D(0, 0, 0);
    // Same ray-cast as GetUtilisation() but against fireDiagramFaces
    var (intersection, _) = RayCastIntoSurface(origin, demand, fireDiagramFaces);
    if (intersection == null) { Util3D_Fire = -1; return; }
    Util3D_Fire = Math.Round(
        Points.Distance3D(origin, demand) / Points.Distance3D(origin, intersection) * 100.0,
        1);
}

// New: "Run all methods" runner — Phase 3
// Captures the full expression narrative produced by each method's
// existing reporting code, so the checking engineer sees all four
// methods' workings on one page.

public class FireMethodResult
{
    public FDesignMethod Method;
    public bool Applicable;
    public string ApplicabilityNote;
    public bool Pass;
    public double Util3D_Fire;          // -1 if not applicable / not produced by this method
    public List<Formula> Expressions;   // FULL working narrative — same Formulas the method
                                        // already builds in single-method mode
}

public List<FireMethodResult> RunAllFireMethods(Column col)
{
    var results = new List<FireMethodResult>();
    var methods = new[] {
        FDesignMethod.Table,
        FDesignMethod.Isotherm_500,
        FDesignMethod.Zone_Method,
        FDesignMethod.Advanced
    };

    // Snapshot mutable state so each method runs in isolation
    var originalMethod  = col.FireDesignMethod;
    var savedFaces      = col.fireDiagramFaces;
    var savedVertices   = col.fireDiagramVertices;
    var savedExpressions = new List<Formula>(this.Expressions);

    foreach (var m in methods)
    {
        var r = new FireMethodResult { Method = m, Expressions = new List<Formula>() };

        // Reset the per-method expression list; each method's existing
        // formula-building code writes into Expressions exactly as in
        // single-method mode. We then drain the new entries into r.Expressions.
        int markerIndex = this.Expressions.Count;

        try
        {
            switch (m)
            {
                case FDesignMethod.Table:
                {
                    if (!IsMethodAApplicable(col, out string reason))
                    {
                        r.Applicable = false;
                        r.ApplicabilityNote = reason;
                        r.Pass = false;
                        r.Util3D_Fire = -1;
                        // Still emit a short note formula so the checker sees why
                        var note = new Formula {
                            Narrative = "Method A — applicability check",
                            Conclusion = $"Not applicable: {reason}",
                            Status = CalcStatus.FAIL
                        };
                        r.Expressions.Add(note);
                    }
                    else
                    {
                        r.Applicable = true;
                        var f = new Formula {
                            Narrative = "Nominal cover for fire and bond requirements",
                            Ref = "EN1992-1-2 5.3.2",
                            Expression = new List<string>()
                        };
                        r.Pass = CheckFireDesignTable(ref f, calcOnly: false);
                        r.Util3D_Fire = -1;        // Method A is binary tabular
                        r.Expressions.Add(f);
                    }
                    break;
                }

                case FDesignMethod.Isotherm_500:
                {
                    r.Applicable = (col.Shape == GeoShape.Rectangular);
                    if (!r.Applicable) { r.ApplicabilityNote = "Currently rectangular only"; break; }

                    BuildFireDiagram(col, new Iso500Reduction());
                    r.Pass = col.CheckIsInsideFireID();
                    col.GetFireUtilisation();
                    r.Util3D_Fire = col.Util3D_Fire;

                    // Build the same narrative as the single-method path:
                    // section reduction (dX, dY), reduced-section properties,
                    // per-bar temperatures and ks(θs), and the demand vs surface check.
                    r.Expressions.Add(BuildIso500Narrative(col));
                    break;
                }

                case FDesignMethod.Zone_Method:
                {
                    r.Applicable = (col.Shape == GeoShape.Rectangular);
                    if (!r.Applicable) { r.ApplicabilityNote = "Currently rectangular only"; break; }

                    BuildFireDiagram(col, new ZoneReduction());
                    r.Pass = col.CheckIsInsideFireID();
                    col.GetFireUtilisation();
                    r.Util3D_Fire = col.Util3D_Fire;

                    // Narrative: kc(θ) sampled at nDiv points along centre line,
                    // kc,m and kc(M), az, reduced-section dimensions,
                    // per-bar ks(θs), demand vs surface check.
                    r.Expressions.Add(BuildZoneMethodNarrative(col));
                    break;
                }

                case FDesignMethod.Advanced:
                {
                    r.Applicable = true;
                    BuildFireDiagram(col, new AdvancedReduction());
                    r.Pass = col.CheckIsInsideFireID();
                    col.GetFireUtilisation();
                    r.Util3D_Fire = col.Util3D_Fire;

                    // Narrative: temperature zone discretisation, per-zone fc(θ),
                    // per-bar fy(θ) and E(θ), surface vertex/face counts,
                    // demand point, intersection point, Util3D_Fire.
                    r.Expressions.Add(BuildAdvancedNarrative(col));
                    break;
                }
            }
        }
        catch (Exception ex)
        {
            r.Applicable = false;
            r.ApplicabilityNote = $"Calculation error: {ex.Message}";
            r.Pass = false;
            r.Util3D_Fire = -1;
        }

        results.Add(r);
    }

    // Restore state — RunAllFireMethods is non-destructive
    col.FDMStr = originalMethod.ToString();
    col.fireDiagramFaces    = savedFaces;
    col.fireDiagramVertices = savedVertices;
    this.Expressions = savedExpressions;

    return results;
}

// In UpdateCalc(): when RunAllMethods is true, emit each method's full
// narrative in sequence with a clear section heading per method.
public void EmitAllFireMethodNarratives(List<FireMethodResult> results)
{
    foreach (var r in results)
    {
        // Section header — distinguishes each method's working block
        var header = new Formula {
            Narrative = $"=== Fire design — {r.Method} " +
                        (r.Method == Column.FireDesignMethod ? "(GOVERNING) " : "") +
                        "===",
            Conclusion = r.Applicable
                ? (r.Pass ? $"PASS — Util3D,fire = {r.Util3D_Fire}%" : "FAIL")
                : $"Not applicable: {r.ApplicabilityNote}",
            Status = !r.Applicable ? CalcStatus.FAIL
                                   : (r.Pass ? CalcStatus.PASS : CalcStatus.FAIL)
        };
        Expressions.Add(header);

        // Then the full working block — every intermediate calc as in single-method mode
        foreach (var f in r.Expressions)
            Expressions.Add(f);
    }
}
```

### 3.5 Test and benchmark suite

Before any of the simplified-method changes go live, build a regression suite covering:

**Cross-method consistency tests** (same input, all four methods — runs through `CompareAllFireMethods()`, the same routine that powers the user-facing comparison feature in Phase 3):

1. Square 400×400 mm, C32/40, 8H25, R120, NEd = 1500 kN, MEdx = MEdy = 100 kNm.
2. Rectangular 300×600 mm, C40/50, 12H25, R90, NEd = 2500 kN, biaxial moments.
3. High-utilisation case: 350×350 mm, C32/40, 4H32, R120, NEd = 0.7·NRd, biaxial.
4. Edge of Method A applicability: braced column with l₀,fi = 2.9 m vs 3.1 m (the second should fall back to Annex B / Advanced).
5. Variable-load-dominated column (Qk1/Gk = 1.0): tests the ηfi fallback against an explicit fire combination.

Expected: Table ≥ Iso500 ≈ Zone ≥ Advanced in conservatism. If Iso500 / Zone allow significantly more capacity than Advanced for the same input, that's a flag.

**The "Run all methods" output as a checking aid.** Beyond the regression suite, the same `RunAllFireMethods()` machinery is exposed to engineers via the `RunAllMethods` UI input (Phase 3, Task 4). When ticked, the calc emits the **complete working from each of the four methods** — every lookup, every intermediate factor, every reduced-section dimension — as separate sections within the same calc output. A reviewing engineer can then verify each method's working line by line: the `μfi` and tabular lookup for Method A, the temperature contour and reduced-section squash for Iso500, the `kc(θ)` samples and `az` for Zone Method, and the failure-surface check for Advanced. This makes it easy to spot, for example, that two methods with similar reduced sections produce materially different utilisations because of the partial-factor treatment, or that a chosen method's result is anomalous compared to its neighbours.

**Component-vs-failure-surface comparison** (the canonical demonstrator):

- 400×400 square column, C32/40, 8H25, R120, NEd = 0.5·NRd_fi.
- Apply MEdx = MEdy = 0.7·MyRd,fi (uniaxial capacity at this NEd).
- Component check: each axis "passes" by 30%.
- Failure-surface check: utilisation ≈ 1.4 (i.e. fail).
- Validates that the new code is doing what we expect.

**Published test data validation:**

- Ottawa NRC column tests (Lie & Woollerton dataset).
- Braunschweig TUBr column tests.
- Liège ULg column tests.
- Ghent column tests.

Expected: predicted fire resistance time using Advanced (full T-dependent failure surface) within ±20% of test result for >80% of cases. This is the bar set in the literature for the zone method; failure to meet it would suggest a deeper bug in the temperature solver or material reduction.

**Numerical sanity tests:**

- Setting kc, kf to 1.0 everywhere should reduce the fire diagram to the ambient diagram (modulo discretisation noise).
- Setting an extremely short fire duration (R = 1 minute) should give negligible section reduction and the fire diagram should closely match ambient.

### 3.6 Risk register

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Refactor breaks ambient ULS path | Low | High | No changes to ambient code; isolate fire path changes |
| Performance regression (Advanced is slower than component check) | Medium | Low | Cache fire diagram by R; only rebuild when R or section changes; profile against current behaviour |
| Test suite catches new bug-vs-bug interaction in Advanced path | Medium | Medium | Run published-test validation before merging Phase 1; gate behind a feature flag if uncertain |
| User sees different (often higher) utilisations after fix and assumes regression | High | Low | Release notes documenting expected change; provide before/after benchmark cases |
| Method A validity guards (Phase 4) break legacy projects that quietly relied on misuse | Medium | Medium | Phase 4 separately; provide warning-only mode initially before hard fail |

---

## 4. References

### Standards (current UK practice)

- BSI. **BS EN 1992-1-1:2004 +A1:2014**. *Eurocode 2: Design of concrete structures — Part 1-1: General rules and rules for buildings.* With UK National Annex (incorporating National Amendment No. 1).
- BSI. **BS EN 1992-1-2:2004**. *Eurocode 2: Design of concrete structures — Part 1-2: General rules — Structural fire design.* With UK National Annex.
- BSI. **PD 6687:2006**. *Background paper to the UK National Annexes to BS EN 1992-1.*
- BSI. **BS EN 1991-1-2:2002**. *Eurocode 1: Actions on structures — Part 1-2: General actions — Actions on structures exposed to fire.*
- BSI. **BS EN 1990:2002 +A1:2005**. *Eurocode — Basis of structural design.*

### Standards (second generation, transition)

- BSI. **BS EN 1992-1-1:2023**. *Eurocode 2: Design of concrete structures — General rules — Rules for buildings, bridges and civil engineering structures.* Published 30 November 2023.
- BSI. **BS EN 1992-1-2:2023**. *Eurocode 2: Design of concrete structures — General rules — Structural fire design.* Published 30 November 2023.

### Practitioner guidance

- Institution of Structural Engineers. ***Manual for the design of concrete building structures to Eurocode 2.*** London: IStructE Ltd, 2006 (current).
- The Concrete Centre. **CCIP-060** ***How to Design Concrete Structures using Eurocode 2.*** 2nd edition, February 2018, revised January 2022.
- Brooker, O. **CCIP-051** ***Concrete Buildings Scheme Design Manual to Eurocode 2.*** The Concrete Centre, 2009 (Amendment 1, March 2010).
- Goodchild, C.H., Webster, R.M. & Elliott, K.S. ***Economic Concrete Frame Elements to Eurocode 2.*** The Concrete Centre, 2009.
- Moss, R.M. & Brooker, O. *How to design concrete structures using Eurocode 2: Columns* (TCC/03/20). The Concrete Centre, 2006.
- Fraser, A.S. & Jones, A.E.K. *How to design concrete structures using Eurocode 2: Structural fire design.* The Concrete Centre, 2009.

### fib Model Code

- fib (International Federation for Structural Concrete). ***Model Code for Concrete Structures 2010.*** Berlin: Ernst & Sohn, 2013.
- fib. ***Model Code for Concrete Structures 2020.*** Lausanne: fib, 2024.

### Background and validation

- Joint Research Centre. *Background documents to EN 1992-1-2: Eurocode 2: Design of concrete structures – Part 1-2: General rules – Structural fire design.* CEN/TC 250/SC 2.
- Westerberg, B. *Second order effects in slender concrete structures — background to the rules in EC2.* KTH Civil Engineering, Stockholm.
- Franssen, J.-M. *Fire resistance of reinforced concrete columns — Belgian method N°1 (tabulated data).* Background document, 2001.
- Various — peer-reviewed validations of Annex B.1 / B.2 against fire test data from NRC Ottawa, TUBr Braunschweig, ULg Liège and Ghent.

---

## Appendix A — Code line references (vivid-orange/ACE @ main)

For PR description / issue write-up:

| Subject | File | Approximate location |
|---|---|---|
| Component check (Iso500) | Calculations.cs | `CheckFireIsotherm500_Rectangular()`, final `bool res = (...)` line |
| Component check (Zone) | Calculations.cs | `CheckFireZoneMethod_Rectangular()`, final `bool res = (...)` line |
| Mₓ formula bug | Calculations.cs | Both methods, `Mx = As1Fsd * Math.Abs(yy - ...) + As1Fsd * (col.LY - 2 * yy);` |
| Partial factor inconsistency (Iso500) | Calculations.cs | `As1Fsd += As * col.SteelGrade.Fy * ...` (no /1.15) and `X = As1Fsd / ... / col.ConcreteGrade.Fc` (no /1.5, no αcc) |
| Hard-coded ηfi = 0.7 | Calculations.cs | `UpdateCalc()`, FireLoad construction; also `CheckFireIsotherm500(allLoads)` and `CheckFireZoneMethod(allLoads)` overloads |
| Method A validity guards missing | Calculations.cs | `CheckFireDesignTable(ref Formula f1, bool calcOnly = false)` |
| Working Advanced path | Calculations.cs | `UpdateAdvancedFireCheck()` and `UpdateFireID()` |
| Existing fire diagram builder | Calculations.cs | `UpdateFireID()` — refactor target |
| Existing fire-load inclusion check | Column.cs | `CheckIsInsideFireID()` and `isInsideInteractionDiagram()` with `firecheck: true` |
| Ambient utilisation routine (template for fire) | Column.cs | `GetUtilisation()` |
| Mislabelled clause references | Calculations.cs | `f.Ref = "EN1992-1-2 ANNEX B.2"` in Iso500 (should be B.1); Zone also labelled B.1 (should be B.2) |

---

*Document prepared as part of structural engineering audit of fire-design routines. For PR / issue submission to the upstream repository, this document can serve as the rationale; the per-finding sections in §2.3 map directly to discrete commits in the phased plan in §3.3.*
