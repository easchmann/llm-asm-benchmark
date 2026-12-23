# spark_faceflux -- face fluxes for the compressible Euler equations.
#
# WENO-Z reconstruction with flattening, Davis wave speeds, hybrid HLL
# switch and quadratic artificial viscosity.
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
    vmovsd 56*fjo+88(\base), %xmm1
    vsubsd 56*fjo-24(\base), %xmm1, %xmm1
    vandpd CABSMASK(%rip), %xmm1, %xmm1
    # den = max(|p_{j+2} - p_{j-2}|, 1e-99)
    vmovsd 56*fjo+144(\base), %xmm2
    vsubsd 56*fjo-80(\base), %xmm2, %xmm2
    vandpd CABSMASK(%rip), %xmm2, %xmm2
    vmovsd C_1EM99(%rip), %xmm3
    vmaxsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm2, %xmm1, %xmm3                # beta = d / den
    # z = d / (gamma_j * p_j)
    vmovsd 56*fjo+40(\base), %xmm2
    vmulsd 56*fjo+32(\base), %xmm2, %xmm2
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
    vmovsd 56*fjo+64(\base), %xmm6
    vcmpsd $1, 56*fjo-48(\base), %xmm6, %xmm6
    vmovsd C_ONE(%rip), %xmm7
    vblendvpd %xmm6, %xmm5, %xmm7, %xmm5      # mask -> val_j, else 1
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
    vmovapd %xmm6, %xmm14                     # numerator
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
    vmovapd %xmm6, %xmm15                     # numerator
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
    vblendvpd %xmm5, %xmm2, %xmm14, %xmm14    # mask -> s2, else R
    vblendvpd %xmm5, %xmm2, %xmm15, %xmm15    # mask -> s2, else L
.if \kind == 0
    vmaxsd %xmm8, %xmm14, %xmm14
    vmaxsd %xmm8, %xmm15, %xmm15
.endif
.if \kind == 4
    vmaxsd %xmm9, %xmm14, %xmm14
    vblendvpd nop
.endif
    vmovsd %xmm15, \off(\dstL)                # left-face value
    vmovsd %xmm14, \off(\dstR)                # right-face value
.endm
