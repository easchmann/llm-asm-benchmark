# spark_faceflux -- face fluxes for the compressible Euler equations.
#
# Pseudo-Riemann solver with WENO-Z reconstruction, unlimited/limited
# (flattened) blending, Davis wave speeds, hybrid HLL switch and
# quadratic artificial viscosity.
#
# GNU assembler (gas), AT&T syntax, x86-64 System V ABI, AVX (no AVX-512).
# No external calls.  Stack frame is fully static; all state flows through
# stack slots addressed relative to %rsp.
#
# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)
#
# args: %rdi=n  %rsi=q  %rdx=shock  %rcx=hybrid
#       xmm0=tiny  xmm1=smalldens  xmm2=smallpres  xmm3=cvisc  %r8=flux

    .set COEFF,   0        # flattening coefficient (double)
    .set WT1,     8
    .set WT2,     16
    .set WT3,     24
    .set WTS,     32
    .set SP1,     40
    .set LEFTS,   48       # left face state (7 doubles: rho,u,v,w,p,gamma,e)
    .set RIGHTS,  104      # right face state
    .set LC,      160      # left sound speed
    .set RC,      168      # right sound speed
    .set UL,      176      # left conserved vector (5 doubles)
    .set UR,      216
    .set FL,      256      # left physical flux (5 doubles)
    .set FR,      296
    .set FSL,     336      # S_L
    .set FSR,     344      # S_R
    .set QQ,      352      # qs (contact speed)
    .set PP,      360      # ps (star pressure)
    .set HYB,     368      # hybrid flag (long)
    .set SCR,     376      # 7 doubles scratch for RECON
    .set FU,      432      # face flux before viscosity (5 doubles)

    .section .rodata
    .p2align 4
C_ONE:      .double 1.0
C_ZERO:     .double 0.0
C_HALF:     .double 0.5
C_13_12:    .double 1.0833333333333333
C_QUARTER:  .double 0.25
C_SIXTH:    .double 0.16666666666666666
C_PT1:      .double 0.1
C_PT6:      .double 0.6
C_PT3:      .double 0.3
C_PT85:     .double 0.85
C_PT75:     .double 0.75
C_TEN:      .double 10.0
C_1EM36:    .double 1e-36
C_1EM99:    .double 1e-99
CABSMASK:   .quad 0x7fffffffffffffff
            .quad 0

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
    .p2align 4

# ---------------------------------------------------------------------------
# FLATTEN base : compute flattening coefficient for the cell whose q slot
# base pointer is in \base; store double to COEFF(%rsp).
# Clobbers xmm0-xmm7.  Branch free.
# ---------------------------------------------------------------------------
.macro FLATTEN base
    vmovsd C_ONE(%rip), %xmm0                 # coeff accumulator = 1
    .set fjo, -1
    .rept 3                                   # j = c + fjo, fjo = -1,0,1
    # d = |p_{j+1} - p_{j-1}|
    vmovsd 56*\fjo+88(\base), %xmm1
    vsubsd 56*\fjo-24(\base), %xmm1, %xmm1
    vandpd CABSMASK(%rip), %xmm1, %xmm1
    # den = max(|p_{j+2} - p_{j-2}|, 1e-99)
    vmovsd 56*\fjo+144(\base), %xmm2
    vsubsd 56*\fjo-80(\base), %xmm2, %xmm2
    vandpd CABSMASK(%rip), %xmm2, %xmm2
    vmovsd C_1EM99(%rip), %xmm3
    vmaxsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm2, %xmm1, %xmm3                # beta = d / den
    # z = d / (gamma_j * p_j)
    vmovsd 56*\fjo+40(\base), %xmm2
    vmulsd 56*\fjo+32(\base), %xmm2, %xmm2
    vdivsd %xmm2, %xmm1, %xmm2
    # val2 = min( (0.75 - z) / 0.5 , 1 )
    vmovsd C_PT75(%rip), %xmm4
    vsubsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm4, %xmm4
    vminsd C_ONE(%rip), %xmm4, %xmm4
    # val1 = clamp( (0.85 - beta) / 0.1 , 0, 1 )
    vmovsd C_PT85(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5
    vmulsd C_TEN(%rip), %xmm5, %xmm5
    vmaxsd C_ZERO(%rip), %xmm5, %xmm5
    vminsd C_ONE(%rip), %xmm5, %xmm5
    vmaxsd %xmm4, %xmm5, %xmm5                # val_j = max(val1, val2)
    # val = (u_{j+1} < u_{j-1}) ? val_j : 1
    vmovsd 56*\fjo+64(\base), %xmm6
    vcmpsd $1, 56*\fjo-48(\base), %xmm6, %xmm6
    vmovsd C_ONE(%rip), %xmm7
    vblendvpd %xmm5, %xmm7, %xmm6, %xmm5
    vminsd %xmm5, %xmm0, %xmm0                # coeff = min(coeff, val)
    .set fjo, fjo+1
    .endr
    vmovsd %xmm0, COEFF(%rsp)
.endm

# ---------------------------------------------------------------------------
# RECONVAR base, dstL, dstR, off, kind :
# WENO-Z reconstruction, flattening blend, TVD check and positivity clamps
# for one variable of one cell.  \base points at the cell's density slot;
# \off is the byte offset of the variable inside a cell slot; \kind: 0 =
# density (clamped to smalldens), 4 = pressure (clamped to smallpres),
# otherwise no clamp.  left-face value -> [\dstL+\off],
# right-face value -> [\dstR+\off].
# s0..s4: %xmm0..%xmm4; c1,c2,c3: %xmm7,%xmm12,%xmm13; temps: xmm5,6,14,15.
# Never touches xmm8-xmm11.  Branch free.
# ---------------------------------------------------------------------------
.macro RECONVAR base, dstL, dstR, off, kind
    vmovsd \off-112(\base), %xmm0             # s0 (cell c-2)
    vmovsd \off-56(\base),  %xmm1             # s1 (cell c-1)
    vmovsd \off(\base),     %xmm2             # s2 (cell c)
    vmovsd \off+56(\base),  %xmm3             # s3 (cell c+1)
    vmovsd \off+112(\base), %xmm4             # s4 (cell c+2)
    # ---- b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2  -> xmm12
    vaddsd %xmm2, %xmm2, %xmm12
    vaddsd %xmm2, %xmm12, %xmm12              # 3s2
    vaddsd %xmm1, %xmm1, %xmm13
    vaddsd %xmm13, %xmm13, %xmm13             # 4s1
    vsubsd %xmm13, %xmm0, %xmm13              # s0 - 4s1
    vaddsd %xmm13, %xmm12, %xmm12             # d2a
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd C_QUARTER(%rip), %xmm12, %xmm12
    vaddsd %xmm1, %xmm1, %xmm13               # 2s1
    vsubsd %xmm13, %xmm0, %xmm13              # s0 - 2s1
    vaddsd %xmm2, %xmm13, %xmm13              # d1a
    vmulsd %xmm13, %xmm13, %xmm13
    vmulsd C_13_12(%rip), %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12             # b1
    # ---- b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2  -> xmm14
    vaddsd %xmm2, %xmm2, %xmm15               # 2s2
    vsubsd %xmm15, %xmm1, %xmm15              # s1 - 2s2
    vaddsd %xmm3, %xmm15, %xmm15              # d1b
    vmulsd %xmm15, %xmm15, %xmm15
    vmulsd C_13_12(%rip), %xmm15, %xmm15
    vsubsd %xmm3, %xmm1, %xmm5                # s1 - s3
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd C_QUARTER(%rip), %xmm5, %xmm5
    vaddsd %xmm5, %xmm15, %xmm14              # b2
    # ---- b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2  -> xmm5
    vaddsd %xmm3, %xmm3, %xmm6                # 2s3
    vsubsd %xmm6, %xmm2, %xmm6                # s2 - 2s3
    vaddsd %xmm4, %xmm6, %xmm6                # d1c
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd C_13_12(%rip), %xmm6, %xmm6
    vaddsd %xmm2, %xmm2, %xmm7                # 2s2
    vaddsd %xmm2, %xmm7, %xmm7                # 3s2
    vaddsd %xmm3, %xmm3, %xmm15               # 2s3
    vaddsd %xmm15, %xmm15, %xmm15             # 4s3
    vsubsd %xmm15, %xmm7, %xmm7               # 3s2 - 4s3
    vaddsd %xmm4, %xmm7, %xmm7                # d2c
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd C_QUARTER(%rip), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm5                # b3
    # ---- tau = |b1 - b3| ; c_k = 1 + tau/(b_k + 1e-36)
    vsubsd %xmm5, %xmm12, %xmm6
    vandpd CABSMASK(%rip), %xmm6, %xmm6       # tau
    vaddsd C_1EM36(%rip), %xmm12, %xmm7
    vdivsd %xmm7, %xmm6, %xmm7
    vaddsd C_ONE(%rip), %xmm7, %xmm7          # c1
    vaddsd C_1EM36(%rip), %xmm14, %xmm15
    vdivsd %xmm15, %xmm6, %xmm15
    vaddsd C_ONE(%rip), %xmm15, %xmm12        # c2
    vaddsd C_1EM36(%rip), %xmm5, %xmm14
    vdivsd %xmm14, %xmm6, %xmm14
    vaddsd C_ONE(%rip), %xmm14, %xmm13        # c3
    # ---- right-face value: weights 0.1 c1, 0.6 c2, 0.3 c3
    vmulsd C_PT1(%rip), %xmm7, %xmm5
    vmovsd %xmm5, WT1(%rsp)
    vmulsd C_PT6(%rip), %xmm12, %xmm5
    vmovsd %xmm5, WT2(%rsp)
    vmulsd C_PT3(%rip), %xmm13, %xmm5
    vmovsd %xmm5, WT3(%rsp)
    vmovsd WT1(%rsp), %xmm5
    vaddsd WT2(%rsp), %xmm5, %xmm5
    vaddsd WT3(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, WTS(%rsp)
    # A1 = 2 s0 - 7 s1 + 11 s2
    vaddsd %xmm1, %xmm1, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5                # 8s1
    vsubsd %xmm1, %xmm5, %xmm5                # 7s1
    vaddsd %xmm2, %xmm2, %xmm6                # 2s2
    vaddsd %xmm6, %xmm6, %xmm6                # 4s2
    vaddsd %xmm2, %xmm6, %xmm6                # 5s2
    vaddsd %xmm6, %xmm6, %xmm6                # 10s2
    vaddsd %xmm2, %xmm6, %xmm6                # 11s2
    vaddsd %xmm5, %xmm6, %xmm6                # 11s2 - 7s1
    vaddsd %xmm0, %xmm0, %xmm5                # 2s0
    vaddsd %xmm5, %xmm6, %xmm6                # A1
    vmulsd WT1(%rsp), %xmm6, %xmm6
    vmovsd %xmm6, %xmm14                      # numerator
    # A2 = -s1 + 5 s2 + 2 s3
    vaddsd %xmm2, %xmm2, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5                # 5s2
    vaddsd %xmm3, %xmm3, %xmm6                # 2s3
    vaddsd %xmm5, %xmm6, %xmm6
    vsubsd %xmm1, %xmm6, %xmm6                # A2
    vmulsd WT2(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm14, %xmm14
    # A3 = 2 s2 + 5 s3 - s4
    vaddsd %xmm3, %xmm3, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5                # 5s3
    vaddsd %xmm2, %xmm2, %xmm6                # 2s2
    vaddsd %xmm5, %xmm6, %xmm6
    vsubsd %xmm4, %xmm6, %xmm6                # A3
    vmulsd WT3(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm14, %xmm14
    vdivsd WTS(%rsp), %xmm14, %xmm14
    vmulsd C_SIXTH(%rip), %xmm14, %xmm14      # right value (unmixed)
    # ---- left-face value: weights 0.3 c1, 0.6 c2, 0.1 c3
    vmulsd C_PT3(%rip), %xmm7, %xmm5
    vmovsd %xmm5, WT1(%rsp)
    vmulsd C_PT6(%rip), %xmm12, %xmm5
    vmovsd %xmm5, WT2(%rsp)
    vmulsd C_PT1(%rip), %xmm13, %xmm5
    vmovsd %xmm5, WT3(%rsp)
    vmovsd WT1(%rsp), %xmm5
    vaddsd WT2(%rsp), %xmm5, %xmm5
    vaddsd WT3(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, WTS(%rsp)
    # B1 = -s0 + 5 s1 + 2 s2
    vaddsd %xmm1, %xmm1, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm1, %xmm5, %xmm5                # 5s1
    vaddsd %xmm2, %xmm2, %xmm6                # 2s2
    vaddsd %xmm5, %xmm6, %xmm6
    vsubsd %xmm0, %xmm6, %xmm6                # B1
    vmulsd WT1(%rsp), %xmm6, %xmm6
    vmovsd %xmm6, %xmm15                      # numerator
    # B2 = 2 s1 + 5 s2 - s3
    vaddsd %xmm1, %xmm1, %xmm5                # 2s1
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6                # 5s2
    vaddsd %xmm5, %xmm6, %xmm6
    vsubsd %xmm3, %xmm6, %xmm6                # B2
    vmulsd WT2(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm15, %xmm15
    # B3 = 11 s2 - 7 s3 + 2 s4
    vaddsd %xmm2, %xmm2, %xmm5                # 2s2
    vaddsd %xmm5, %xmm5, %xmm5                # 4s2
    vaddsd %xmm2, %xmm5, %xmm5                # 5s2
    vaddsd %xmm5, %xmm5, %xmm5                # 10s2
    vaddsd %xmm2, %xmm5, %xmm5                # 11s2
    vaddsd %xmm3, %xmm3, %xmm6                # 2s3
    vaddsd %xmm6, %xmm6, %xmm6                # 4s3
    vaddsd %xmm6, %xmm6, %xmm6                # 8s3
    vsubsd %xmm3, %xmm6, %xmm6                # 7s3
    vsubsd %xmm6, %xmm5, %xmm5                # 11s2 - 7s3
    vaddsd %xmm4, %xmm4, %xmm6                # 2s4
    vaddsd %xmm6, %xmm5, %xmm5                # B3
    vmulsd WT3(%rsp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm15, %xmm15
    vdivsd WTS(%rsp), %xmm15, %xmm15
    vmulsd C_SIXTH(%rip), %xmm15, %xmm15      # left value (unmixed)
    # ---- blend with cell value: v = chi*v + (1-chi)*s2
    vmovsd COEFF(%rsp), %xmm5                 # chi
    vmulsd %xmm5, %xmm14, %xmm14
    vmovsd C_ONE(%rip), %xmm6
    vsubsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm6, %xmm14, %xmm14              # right (mixed)
    vmulsd %xmm5, %xmm15, %xmm15
    vmovsd C_ONE(%rip), %xmm6
    vsubsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm6, %xmm15, %xmm15              # left (mixed)
    # ---- TVD check: (R - s2)(s2 - L) <= 0  ->  both = s2
    vsubsd %xmm2, %xmm14, %xmm5               # R - s2
    vsubsd %xmm15, %xmm2, %xmm6               # s2 - L
    vmulsd %xmm6, %xmm5, %xmm5
    vcmpsd $2, C_ZERO(%rip), %xmm5, %xmm5     # mask: prod <= 0
    vblendvpd %xmm2, %xmm14, %xmm5, %xmm14
    vblendvpd %xmm2, %xmm15, %xmm5, %xmm15
.if \kind == 0
    vmaxsd %xmm8, %xmm14, %xmm14
    vmaxsd %xmm8, %xmm15, %xmm15
.endif
.if \kind == 4
    vmaxsd %xmm9, %xmm14, %xmm14
    vmaxsd %xmm9, %xmm15, %xmm15
.endif
    vmovsd %xmm15, \off(\dstL)                # left-face value
    vmovsd %xmm14, \off(\dstR)                # right-face value
.endm

.macro RECON base, dstL, dstR
    RECONVAR \base, \dstL, \dstR, 0,  0       # density
    RECONVAR \base, \dstL, \dstR, 8,  -1      # u
    RECONVAR \base, \dstL, \dstR, 16, -1      # v
    RECONVAR \base, \dstL, \dstR, 24, -1      # w
    RECONVAR \base, \dstL, \dstR, 32, 4       # pressure
    RECONVAR \base, \dstL, \dstR, 40, -1      # gamma
    RECONVAR \base, \dstL, \dstR, 48, -1      # internal energy / volume
.endm

# ---------------------------------------------------------------------------
# SIDEWORK st, cout, fout, cs :
# For one face state at slot \st (rho,u,v,w,p,gamma,e): compute conserved
# vector -> \cout, physical flux -> \fout, sound speed -> \cs.
# Clobbers xmm0-xmm7.
# ---------------------------------------------------------------------------
.macro SIDEWORK st, cout, fout, cs
    vmovsd \st+0(%rsp),  %xmm0                # rho
    vmovsd \st+8(%rsp),  %xmm1                # u
    vmovsd \st+16(%rsp), %xmm2                # v
    vmovsd \st+24(%rsp), %xmm3                # w
    vmovsd \st+32(%rsp), %xmm4                # p
    vmovsd \st+40(%rsp), %xmm5                # gamma
    vmovsd \st+48(%rsp), %xmm6                # e (internal energy / volume)
    # c = sqrt(gamma * p / rho)
    vmulsd %xmm4, %xmm5, %xmm7
    vdivsd %xmm0, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7
    vmovsd %xmm7, \cs(%rsp)
    # conserved (rho, rho u, rho v, rho w, ...) and flux (rho u, ...)
    vmovsd %xmm0, \cout+0(%rsp)
    vmulsd %xmm1, %xmm0, %xmm7
    vmovsd %xmm7, \cout+8(%rsp)
    vmovsd %xmm7, \fout+0(%rsp)
    vmulsd %xmm2, %xmm0, %xmm7
    vmovsd %xmm7, \cout+16(%rsp)
    vmulsd %xmm3, %xmm0, %xmm7
    vmovsd %xmm7, \cout+24(%rsp)
    # u^2 + v^2 + w^2  (gamma dead, reuse xmm5)
    vmulsd %xmm1, %xmm1, %xmm5
    vmulsd %xmm2, %xmm2, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5
    vmulsd %xmm3, %xmm3, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5
    # F1 = rho u u + p
    vmulsd %xmm1, %xmm0, %xmm7
    vmulsd %xmm1, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vmovsd %xmm7, \fout+8(%rsp)
    # F2 = rho u v
    vmulsd %xmm1, %xmm0, %xmm7
    vmulsd %xmm2, %xmm7, %xmm7
    vmovsd %xmm7, \fout+16(%rsp)
    # F3 = rho u w
    vmulsd %xmm1, %xmm0, %xmm7
    vmulsd %xmm3, %xmm7, %xmm7
    vmovsd %xmm7, \fout+24(%rsp)
    # E = 0.5 rho |u|^2 + e
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd C_HALF(%rip), %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, \cout+32(%rsp)
    # F4 = (E + p) u
    vaddsd %xmm4, %xmm5, %xmm7
    vmulsd %xmm1, %xmm7, %xmm7
    vmovsd %xmm7, \fout+32(%rsp)
.endm

# ---------------------------------------------------------------------------
# STARFACE st, uo, fo : star-state flux for one side of the contact.
# %xmm0 = S.  Reads qs from QQ(%rsp), ps from PP(%rsp).
# Produces flux components in xmm1..xmm5.  Clobbers xmm5,6,7,12,13,14,15.
# ---------------------------------------------------------------------------
.macro STARFACE st, uo, fo
    vmovsd QQ(%rsp), %xmm12                   # qs
    vsubsd \st+8(%rsp), %xmm0, %xmm6          # S - u
    vsubsd %xmm12, %xmm0, %xmm7               # S - qs
    vdivsd %xmm7, %xmm6, %xmm13               # r = (S-u)/(S-qs)
    # k0: r*rho
    vmulsd \uo+0(%rsp), %xmm13, %xmm14
    vsubsd \uo+0(%rsp), %xmm14, %xmm15
    vmulsd %xmm0, %xmm15, %xmm15
    vaddsd \fo+0(%rsp), %xmm15, %xmm1
    # k1: r*rho*qs
    vmulsd %xmm12, %xmm14, %xmm14
    vsubsd \uo+8(%rsp), %xmm14, %xmm15
    vmulsd %xmm0, %xmm15, %xmm15
    vaddsd \fo+8(%rsp), %xmm15, %xmm2
    # k2: r*rho*v
    vmulsd \uo+16(%rsp), %xmm13, %xmm14
    vsubsd \uo+16(%rsp), %xmm14, %xmm15
    vmulsd %xmm0, %xmm15, %xmm15
    vaddsd \fo+16(%rsp), %xmm15, %xmm3
    # k3: r*rho*w
    vmulsd \uo+24(%rsp), %xmm13, %xmm14
    vsubsd \uo+24(%rsp), %xmm14, %xmm15
    vmulsd %xmm0, %xmm15, %xmm15
    vaddsd \fo+24(%rsp), %xmm15, %xmm4
    # k4: E*r + (ps*qs - p*u)/(S - qs)
    vmulsd \uo+32(%rsp), %xmm13, %xmm14
    vmovsd \st+32(%rsp), %xmm5                # p
    vmulsd \st+8(%rsp), %xmm5, %xmm5          # p*u
    vmovsd %xmm12, %xmm15
    vmulsd PP(%rsp), %xmm15, %xmm15           # ps*qs
    vsubsd %xmm5, %xmm15, %xmm15              # ps*qs - p*u
    vdivsd %xmm7, %xmm15, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14             # star4
    vsubsd \uo+32(%rsp), %xmm14, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd \fo+32(%rsp), %xmm14, %xmm5
.endm

# copy 5 stack doubles \s.. -> \d..
.macro COPY5 s, d
    vmovsd \s+0(%rsp),  %xmm1
    vmovsd %xmm1, \d+0(%rsp)
    vmovsd \s+8(%rsp),  %xmm1
    vmovsd %xmm1, \d+8(%rsp)
    vmovsd \s+16(%rsp), %xmm1
    vmovsd %xmm1, \d+16(%rsp)
    vmovsd \s+24(%rsp), %xmm1
    vmovsd %xmm1, \d+24(%rsp)
    vmovsd \s+32(%rsp), %xmm1
    vmovsd %xmm1, \d+32(%rsp)
.endm

# ---------------------------------------------------------------------------
spark_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $480, %rsp

    movq  %rsi, %r12                          # q
    movq  %rdi, %r14                          # n
    movq  %rdx, %r15                          # shock
    movq  %r8,  %r13                          # flux (advances 40/face)
    movq  %rcx, HYB(%rsp)                     # hybrid
    vmovsd %xmm0, %xmm11, %xmm11              # tiny      (persistent)
    vmovsd %xmm1, %xmm8,  %xmm8               # smalldens (persistent)
    vmovsd %xmm2, %xmm9,  %xmm9               # smallpres (persistent)
    vmovsd %xmm3, %xmm10, %xmm10              # cvisc     (persistent)

    xorl  %ebx, %ebx                          # f = 0
.Lloop:
    # ---- step 1 & 2: cell f-1 -> face left state (LEFTS)
    imulq $56, %rbx, %rdi
    addq  %r12, %rdi
    addq  $168, %rdi                          # rdi = q + 56*(f+3) : cell f-1
    FLATTEN %rdi
    leaq  SCR(%rsp), %rsi
    leaq  LEFTS(%rsp), %rdx
    RECON  %rdi, %rsi, %rdx
    # ---- cell f -> face right state (RIGHTS)
    addq  $56, %rdi                           # cell f
    FLATTEN %rdi
    leaq  RIGHTS(%rsp), %rsi
    leaq  SCR(%rsp), %rdx
    RECON  %rdi, %rsi, %rdx

    # ---- step 3 guard: any of rhoL,rhoR,pL,pR in (0, tiny) -> zero flux
    vmovsd LEFTS(%rsp),  %xmm0
    vmovsd RIGHTS(%rsp), %xmm1
    vmovsd LEFTS+32(%rsp), %xmm2
    vmovsd RIGHTS+32(%rsp), %xmm3
    vxorpd %xmm15, %xmm15, %xmm15
    vcomisd %xmm15, %xmm0
    jbe 1f
    vcomisd %xmm11, %xmm0
    jb .Lzeroflux
1:  vcomisd %xmm15, %xmm1
    jbe 1f
    vcomisd %xmm11, %xmm1
    jb .Lzeroflux
1:  vcomisd %xmm15, %xmm2
    jbe 1f
    vcomisd %xmm11, %xmm2
    jb .Lzeroflux
1:  vcomisd %xmm15, %xmm3
    jbe 1f
    vcomisd %xmm11, %xmm3
    jb .Lzeroflux
1:
    SIDEWORK LEFTS,  UL, FL, LC
    SIDEWORK RIGHTS, UR, FR, RC

    # Davis wave speeds: SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR)
    vmovsd LEFTS+8(%rsp),  %xmm1              # uL
    vmovsd RIGHTS+8(%rsp), %xmm2              # uR
    vmovsd LC(%rsp), %xmm3
    vmovsd RC(%rsp), %xmm4
    vsubsd %xmm3, %xmm1, %xmm5
    vsubsd %xmm4, %xmm2, %xmm6
    vminsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, FSL(%rsp)
    vaddsd %xmm3, %xmm1, %xmm5
    vaddsd %xmm4, %xmm2, %xmm6
    vmaxsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, FSR(%rsp)

    # hybrid path?
    cmpq  $0, HYB(%rsp)
    je    .Lhllc
    cmpq  $0, (%r15,%rbx,8)                   # shock flag of cell f-1
    jne   .Lhyb
    cmpq  $0, 8(%r15,%rbx,8)                  # shock flag of cell f
    je    .Lhllc
.Lhyb:
    vmovsd FSL(%rsp), %xmm0
    vcomisd C_ZERO(%rip), %xmm0
    ja    .LfluxL                             # SL > 0 -> FL
    vmovsd FSR(%rsp), %xmm0
    vcomisd C_ZERO(%rip), %xmm0
    jb    .LfluxR                              # SR < 0 -> FR
    jmp   .Lhllavg

.Lhllc:
    vmovsd FSL(%rsp), %xmm0                   # SL
    vcomisd C_ZERO(%rip), %xmm0
    jae   .LfluxL                             # SL >= 0 -> FL
    # qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
    #      / (rhoR (SR-uR) - rhoL (SL-uL))
    vmovsd LEFTS+8(%rsp),  %xmm1              # uL
    vmovsd RIGHTS+8(%rsp), %xmm2              # uR
    vmovsd FSL(%rsp), %xmm0                   # SL
    vmovsd FSR(%rsp), %xmm3                   # SR
    vsubsd %xmm1, %xmm0, %xmm4                # SL - uL
    vsubsd %xmm2, %xmm3, %xmm5                # SR - uR
    vmovsd RIGHTS(%rsp), %xmm6
    vmulsd %xmm5, %xmm6, %xmm6                # rhoR (SR-uR)
    vmovsd LEFTS(%rsp), %xmm7
    vmulsd %xmm4, %xmm7, %xmm7                # rhoL (SL-uL)
    vsubsd %xmm7, %xmm6, %xmm15               # denominator
    vmovsd %xmm15, SP1(%rsp)
    vmovsd RIGHTS(%rsp), %xmm6
    vmulsd %xmm5, %xmm6, %xmm6
    vmovsd LEFTS(%rsp), %xmm7
    vmulsd %xmm4, %xmm7, %xmm7
    vmulsd %xmm2, %xmm6, %xmm6                # rhoR uR (SR-uR)
    vmulsd %xmm1, %xmm7, %xmm7                # rhoL uL (SL-uL)
    vsubsd %xmm7, %xmm6, %xmm6
    vaddsd LEFTS+32(%rsp), %xmm6, %xmm6       # + pL
    vsubsd RIGHTS+32(%rsp), %xmm6, %xmm6      # - pR
    vdivsd SP1(%rsp), %xmm6, %xmm6            # qs
    vmovsd %xmm6, QQ(%rsp)
    # ps = rhoL (SL-uL) (qs-uL) + pL
    vsubsd %xmm1, %xmm6, %xmm7                # qs - uL
    vmulsd %xmm4, %xmm7, %xmm7                # (SL-uL)(qs-uL)
    vmulsd LEFTS(%rsp), %xmm7, %xmm7          # * rhoL
    vaddsd LEFTS+32(%rsp), %xmm7, %xmm7       # + pL
    vmovsd %xmm7, PP(%rsp)
    # choose side
    vcomisd C_ZERO(%rip), %xmm6               # qs >= 0 ?
    jae   .LstarL                             # left side, S = SL
    vcomisd C_ZERO(%rip), %xmm3               # SR >= 0 ?
    jae   .LstarR                             # right side, S = SR
    jmp   .LfluxR                             # SR < 0 -> FR

.LstarL:
    vmovsd FSL(%rsp), %xmm0                   # S = SL
    STARFACE LEFTS, UL, FL
    vmovsd %xmm1, FU+0(%rsp)
    vmovsd %xmm2, FU+8(%rsp)
    vmovsd %xmm3, FU+16(%rsp)
    vmovsd %xmm4, FU+24(%rsp)
    vmovsd %xmm5, FU+32(%rsp)
    jmp   .Lvisc
.LstarR:
    vmovsd FSR(%rsp), %xmm0                   # S = SR
    STARFACE RIGHTS, UR, FR
    vmovsd %xmm1, FU+0(%rsp)
    vmovsd %xmm2, FU+8(%rsp)
    vmovsd %xmm3, FU+16(%rsp)
    vmovsd %xmm4, FU+24(%rsp)
    vmovsd %xmm5, FU+32(%rsp)
    jmp   .Lvisc

.LfluxL:
    COPY5 FL, FU
    jmp   .Lvisc
.LfluxR:
    COPY5 FR, FU
    jmp   .Lvisc

# HLL (hybrid on shocks): (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR - SL)
.Lhllavg:
    vmovsd FSR(%rsp), %xmm1                   # SR
    vmovsd FSL(%rsp), %xmm2                   # SL
    vsubsd %xmm2, %xmm1, %xmm3                # SR - SL
    vmulsd %xmm2, %xmm1, %xmm4                # SR*SL
    .set fkk, 0
    .rept 5
    vmovsd FL+fkk(%rsp), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5                # SR*FL_k
    vmovsd FR+fkk(%rsp), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6                # SL*FR_k
    vsubsd %xmm6, %xmm5, %xmm5
    vmovsd UR+fkk(%rsp), %xmm7
    vsubsd UL+fkk(%rsp), %xmm7, %xmm7         # UR_k - UL_k
    vmulsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5
    vdivsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, FU+fkk(%rsp)
    .set fkk, fkk+8
    .endr
    jmp   .Lvisc

.Lzeroflux:
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, FU+0(%rsp)
    vmovsd %xmm1, FU+8(%rsp)
    vmovsd %xmm1, FU+16(%rsp)
    vmovsd %xmm1, FU+24(%rsp)
    vmovsd %xmm1, FU+32(%rsp)
                                              # fall through

# ---- step 4: viscosity.  %rdi still = q slot of cell f.
.Lvisc:
    vmovsd FU+0(%rsp),  %xmm1
    vmovsd FU+8(%rsp),  %xmm2
    vmovsd FU+16(%rsp), %xmm3
    vmovsd FU+24(%rsp), %xmm4
    vmovsd FU+32(%rsp), %xmm5
    # nu = cvisc * max(uA - uB, 0)
    vmovsd -48(%rdi), %xmm0                   # uA  (cell f-1)
    vsubsd 8(%rdi), %xmm0, %xmm0              # uA - uB
    vmaxsd C_ZERO(%rip), %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0               # nu
    # k0: rho
    vmovsd -56(%rdi), %xmm6
    vsubsd (%rdi), %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm6, %xmm1, %xmm1
    # k1: rho u
    vmovsd -56(%rdi), %xmm6
    vmulsd -48(%rdi), %xmm6, %xmm6
    vmovsd (%rdi), %xmm7
    vmulsd 8(%rdi), %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    # k2: rho v
    vmovsd -56(%rdi), %xmm6
    vmulsd -40(%rdi), %xmm6, %xmm6
    vmovsd (%rdi), %xmm7
    vmulsd 16(%rdi), %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    # k3: rho w
    vmovsd -56(%rdi), %xmm6
    vmulsd -32(%rdi), %xmm6, %xmm6
    vmovsd (%rdi), %xmm7
    vmulsd 24(%rdi), %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    # k4: 0.5 rho |u|^2 + e
    vmovsd -48(%rdi), %xmm6
    vmulsd -48(%rdi), %xmm6, %xmm6
    vmovsd -40(%rdi), %xmm7
    vmulsd -40(%rdi), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd -32(%rdi), %xmm7
    vmulsd -32(%rdi), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd -56(%rdi), %xmm6, %xmm6
    vmulsd C_HALF(%rip), %xmm6, %xmm6
    vaddsd -8(%rdi), %xmm6, %xmm6             # + eA
    vmovsd 8(%rdi), %xmm7
    vmulsd 8(%rdi), %xmm7, %xmm7
    vmovsd 16(%rdi), %xmm15
    vmulsd 16(%rdi), %xmm15, %xmm15
    vaddsd %xmm15, %xmm7, %xmm7
    vmovsd 24(%rdi), %xmm15
    vmulsd 24(%rdi), %xmm15, %xmm15
    vaddsd %xmm15, %xmm7, %xmm7
    vmulsd (%rdi), %xmm7, %xmm7
    vmulsd C_HALF(%rip), %xmm7, %xmm7
    vaddsd 48(%rdi), %xmm7, %xmm7             # + eB
    vsubsd %xmm7, %xmm6, %xmm6                # UA4 - UB4
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    # store face flux
    vmovsd %xmm1, (%r13)
    vmovsd %xmm2, 8(%r13)
    vmovsd %xmm3, 16(%r13)
    vmovsd %xmm4, 24(%r13)
    vmovsd %xmm5, 32(%r13)
    addq  $40, %r13
    # next face
    addq  $1, %rbx
    cmpq  %r14, %rbx
    jle   .Lloop

.Ldone:
    addq  $480, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .note.GNU-stack,"",@progbits
