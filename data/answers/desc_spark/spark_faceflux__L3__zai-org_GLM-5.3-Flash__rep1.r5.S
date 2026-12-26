# spark_faceflux -- face fluxes for the compressible Euler equations.
#
# WENO-Z reconstruction (7 variables) with shock flattening, TVD limiter and
# positivity floors, Davis wave speeds, hybrid HLL / HLLC Riemann solver and
# quadratic artificial viscosity.
#
# GNU assembler (gas), AT&T syntax, x86-64 System V ABI, AVX (no AVX-512).
# No external calls.  All temporaries live in a fully static stack frame.
#
# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)
#
# args: %rdi=n  %rsi=q  %rdx=shock  %rcx=hybrid
#       xmm0=tiny  xmm1=smalldens  xmm2=smallpres  xmm3=cvisc  %r8=flux

    .set TINY,      0
    .set SMALLDENS, 8
    .set SMALLPRES, 16
    .set CVISC,     24
    .set CHIL,      32       # flattening coefficient of cell f-1
    .set CHIR,      40       # flattening coefficient of cell f
    .set HYBRID,    48
    .set N,         56
    .set LEFTS,     64       # right-face state of cell f-1 (7 doubles)
    .set RIGHTS,    120      # left-face state of cell f (7 doubles)
    .set UL,        176      # left conserved vector (5 doubles)
    .set UR,        216
    .set FL,        256      # left physical flux (5 doubles)
    .set FR,        296
    .set FU,        336      # face flux (5 doubles, before viscosity)
    .set FSL,       376      # S_L
    .set FSR,       384      # S_R
    .set QS,        392      # contact speed
    .set PS,        400      # star pressure
    # frame size 416

    .section .rodata
    .p2align 4
CABSMASK:   .quad 0x7fffffffffffffff
            .quad 0
C_ONE:      .double 1.0
C_ZERO:     .double 0.0
C_HALF:     .double 0.5
C_SIXTH:    .double 0.16666666666666666
C_13_12:    .double 1.0833333333333333
C_QUARTER:  .double 0.25
C_PT1:      .double 0.1
C_PT6:      .double 0.6
C_PT3:      .double 0.3
C_PT85:     .double 0.85
C_PT75:     .double 0.75
C_TEN:      .double 10.0
C_1EM36:    .double 1e-36
C_1EM99:    .double 1e-99

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
    .p2align 4

# ---------------------------------------------------------------------------
# FLATTEN base, dst : flattening coefficient of the cell whose density slot
# is at \base (q pointer).  Stores the double to \dst(%rsp).
# Clobbers xmm0-xmm7.  Branch free.  q slot: rho 0, u 8, v 16, w 24,
# p 32, gamma 40, e 48; cell stride 56 bytes.
# ---------------------------------------------------------------------------
.macro FLATTEN base, dst
    vmovsd C_ONE(%rip), %xmm0                 # coefficient accumulator = 1
    .set fjo, -1
    .rept 3                                   # j = c + fjo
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
    vmovsd 56*fjo+32(\base), %xmm2            # p_j
    vmulsd 56*fjo+40(\base), %xmm2, %xmm2     # gamma_j * p_j
    vdivsd %xmm2, %xmm1, %xmm2                # z
    # val2 = (0.75 - z) / 0.5, capped at 1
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
    # val_j = compression (u_{j+1} < u_{j-1}) ? val_j : 1
    # mask = all-ones where u_{j+1} < u_{j-1}
    vmovsd 56*fjo+64(\base), %xmm6            # u_{j+1}
    vcmpsd $1, 56*fjo-48(\base), %xmm6, %xmm6
    vandpd  %xmm6, %xmm5, %xmm5               # mask ? val : 0
    vmovsd  C_ONE(%rip), %xmm7
    vandnpd C_ONE(%rip), %xmm6, %xmm7         # ~mask & 1
    vorpd   %xmm7, %xmm5, %xmm5               # mask ? val : 1
    vminsd  %xmm5, %xmm0, %xmm0               # coeff = min(coeff, val_j)
    .set fjo, fjo+1
    .endr
    vmovsd %xmm0, \dst(%rsp)
.endm

# ---------------------------------------------------------------------------
# RECON base, dst, chi, which : WENO-Z reconstruction of the 7 variables of
# the cell whose density slot is \base (q pointer).  For each variable the
# left- and right-face values are formed (TVD limiter couples them), blended
# with the flattening coefficient at \chi(%rsp), positivity floors applied
# (density -> smalldens at v==0, pressure -> smallpres at v==4) and the
# selected face value stored:  which==0 -> right-face value into
# \dst(%rsp,%rax,8);  which==1 -> left-face value.
# Uses %rax as variable index; clobbers xmm0-xmm15.  \base, register.
# ---------------------------------------------------------------------------
.macro RECON base, dst, chi, which
    xorl    %eax, %eax
.Lrc_\@:
    vmovsd  -112(\base,%rax,8), %xmm0         # s0 (cell c-2)
    vmovsd  -56(\base,%rax,8), %xmm1          # s1
    vmovsd  0(\base,%rax,8), %xmm2            # s2
    vmovsd  56(\base,%rax,8), %xmm3           # s3
    vmovsd  112(\base,%rax,8), %xmm4          # s4
    # ---- b1 -> xmm8
    vmovapd %xmm2, %xmm12
    vaddsd  %xmm2, %xmm12, %xmm12             # 2s2
    vaddsd  %xmm2, %xmm12, %xmm12             # 3s2
    vaddsd  %xmm1, %xmm1, %xmm13              # 2s1
    vsubsd  %xmm13, %xmm0, %xmm14             # s0 - 2s1
    vaddsd  %xmm2, %xmm14, %xmm14             # d1a
    vaddsd  %xmm13, %xmm13, %xmm13            # 4s1
    vsubsd  %xmm13, %xmm0, %xmm15             # s0 - 4s1
    vaddsd  %xmm12, %xmm15, %xmm15            # d2a
    vmulsd  %xmm14, %xmm14, %xmm14
    vmulsd  %xmm15, %xmm15, %xmm15
    vmulsd  C_13_12(%rip), %xmm14, %xmm14
    vmulsd  C_QUARTER(%rip), %xmm15, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm8             # b1
    # ---- b2 -> xmm9
    vaddsd  %xmm2, %xmm2, %xmm12              # 2s2
    vsubsd  %xmm12, %xmm1, %xmm12             # s1 - 2s2
    vaddsd  %xmm3, %xmm12, %xmm12             # d1b
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  C_13_12(%rip), %xmm12, %xmm12
    vsubsd  %xmm3, %xmm1, %xmm13              # s1 - s3
    vmulsd  %xmm13, %xmm13, %xmm13
    vmulsd  C_QUARTER(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm9             # b2
    # ---- b3 -> xmm10
    vaddsd  %xmm3, %xmm3, %xmm12              # 2s3
    vsubsd  %xmm12, %xmm2, %xmm12             # s2 - 2s3
    vaddsd  %xmm4, %xmm12, %xmm12             # d1c
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  C_13_12(%rip), %xmm12, %xmm12
    vaddsd  %xmm2, %xmm2, %xmm13              # 2s2
    vaddsd  %xmm2, %xmm13, %xmm13             # 3s2
    vaddsd  %xmm3, %xmm3, %xmm14              # 2s3
    vaddsd  %xmm14, %xmm14, %xmm14            # 4s3
    vsubsd  %xmm14, %xmm13, %xmm13            # 3s2 - 4s3
    vaddsd  %xmm4, %xmm13, %xmm13             # d2c
    vmulsd  %xmm13, %xmm13, %xmm13
    vmulsd  C_QUARTER(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm10            # b3
    # ---- tau = |b1 - b3| -> xmm11 ; c_k = 1 + tau/(b_k+1e-36)
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  CABSMASK(%rip), %xmm11, %xmm11
    vaddsd  C_1EM36(%rip), %xmm8, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  C_ONE(%rip), %xmm12, %xmm12
    vmovapd %xmm12, %xmm5                     # c1
    vaddsd  C_1EM36(%rip), %xmm9, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  C_ONE(%rip), %xmm12, %xmm12
    vmovapd %xmm12, %xmm6                     # c2
    vaddsd  C_1EM36(%rip), %xmm10, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  C_ONE(%rip), %xmm12, %xmm12
    vmovapd %xmm12, %xmm7                     # c3
    # ---- right-face value (weights 0.1c1, 0.6c2, 0.3c3; the polynomials
    # P_k = A_k/6 each carry a 1/6, so the normalised weighted mean is
    # (sum w_k A_k)/(6 * sum w_k) -- the A_k below are the unscaled ones)
    vaddsd  %xmm0, %xmm0, %xmm12              # 2s0
    vaddsd  %xmm1, %xmm1, %xmm13              # 2s1
    vaddsd  %xmm13, %xmm13, %xmm13            # 4s1
    vaddsd  %xmm13, %xmm13, %xmm13            # 8s1
    vsubsd  %xmm1, %xmm13, %xmm13             # 7s1
    vaddsd  %xmm2, %xmm2, %xmm14              # 2s2
    vaddsd  %xmm14, %xmm14, %xmm14            # 4s2
    vaddsd  %xmm14, %xmm14, %xmm14            # 8s2
    vaddsd  %xmm2, %xmm14, %xmm14             # 9s2
    vaddsd  %xmm2, %xmm14, %xmm14             # 10s2
    vaddsd  %xmm2, %xmm14, %xmm14             # 11s2
    vsubsd  %xmm13, %xmm14, %xmm14
    vaddsd  %xmm12, %xmm14, %xmm14            # A1 = 2s0-7s1+11s2
    vmulsd  C_PT1(%rip), %xmm14, %xmm8        # 0.1*A1
    vaddsd  %xmm2, %xmm2, %xmm12              # 2s2
    vaddsd  %xmm12, %xmm12, %xmm12            # 4s2
    vaddsd  %xmm2, %xmm12, %xmm12             # 5s2
    vaddsd  %xmm3, %xmm3, %xmm13              # 2s3
    vaddsd  %xmm13, %xmm12, %xmm12
    vsubsd  %xmm1, %xmm12, %xmm12             # A2 = -s1+5s2+2s3
    vmulsd  C_PT6(%rip), %xmm12, %xmm9        # 0.6*A2
    vaddsd  %xmm2, %xmm2, %xmm12              # 2s2
    vaddsd  %xmm3, %xmm3, %xmm13              # 2s3
    vaddsd  %xmm13, %xmm13, %xmm13            # 4s3
    vaddsd  %xmm3, %xmm13, %xmm13             # 5s3
    vaddsd  %xmm13, %xmm12, %xmm12
    vsubsd  %xmm4, %xmm12, %xmm12             # A3 = 2s2+5s3-s4
    vmulsd  C_PT3(%rip), %xmm12, %xmm10       # 0.3*A3
    vmulsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8              # numerator
    vmulsd  C_PT1(%rip), %xmm5, %xmm9
    vmulsd  C_PT6(%rip), %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  C_PT3(%rip), %xmm7, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9              # denominator
    vdivsd  %xmm9, %xmm8, %xmm12              # (num)/(den)
    vmulsd  C_SIXTH(%rip), %xmm12, %xmm12     # right-face value (raw)
    # ---- left-face value (weights 0.3c1, 0.6c2, 0.1c3)
    vaddsd  %xmm1, %xmm1, %xmm13              # 2s1
    vaddsd  %xmm13, %xmm13, %xmm13            # 4s1
    vaddsd  %xmm1, %xmm13, %xmm13             # 5s1
    vaddsd  %xmm2, %xmm2, %xmm14              # 2s2
    vaddsd  %xmm14, %xmm13, %xmm12            # 5s1+2s2
    vsubsd  %xmm0, %xmm12, %xmm12             # B1 = -s0+5s1+2s2
    vmulsd  C_PT3(%rip), %xmm12, %xmm8        # 0.3*B1
    vaddsd  %xmm1, %xmm1, %xmm13              # 2s1
    vaddsd  %xmm2, %xmm2, %xmm14              # 2s2
    vaddsd  %xmm14, %xmm14, %xmm14            # 4s2
    vaddsd  %xmm2, %xmm14, %xmm14             # 5s2
    vaddsd  %xmm14, %xmm13, %xmm12            # 2s1+5s2
    vsubsd  %xmm3, %xmm12, %xmm12             # B2 = 2s1+5s2-s3
    vmulsd  C_PT6(%rip), %xmm12, %xmm9        # 0.6*B2
    vaddsd  %xmm2, %xmm2, %xmm13              # 2s2
    vaddsd  %xmm13, %xmm13, %xmm13            # 4s2
    vaddsd  %xmm13, %xmm13, %xmm13            # 8s2
    vaddsd  %xmm2, %xmm13, %xmm13             # 9s2
    vaddsd  %xmm2, %xmm13, %xmm13             # 10s2
    vaddsd  %xmm2, %xmm13, %xmm13             # 11s2
    vaddsd  %xmm3, %xmm3, %xmm14              # 2s3
    vaddsd  %xmm14, %xmm14, %xmm14            # 4s3
    vaddsd  %xmm14, %xmm14, %xmm14            # 8s3
    vsubsd  %xmm3, %xmm14, %xmm14             # 7s3
    vsubsd  %xmm14, %xmm13, %xmm12            # 11s2 - 7s3
    vaddsd  %xmm4, %xmm4, %xmm14              # 2s4
    vaddsd  %xmm14, %xmm12, %xmm12            # B3 = 11s2-7s3+2s4
    vmulsd  C_PT1(%rip), %xmm12, %xmm10       # 0.1*B3
    vmulsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8              # numerator
    vmulsd  C_PT3(%rip), %xmm5, %xmm9
    vmulsd  C_PT6(%rip), %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  C_PT1(%rip), %xmm7, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9              # denominator
    vdivsd  %xmm9, %xmm8, %xmm13              # (num)/(den)
    vmulsd  C_SIXTH(%rip), %xmm13, %xmm13     # left-face value (raw)
    # ---- blend with cell value: v = chi*v + (1-chi)*s2
    vmovsd  \chi(%rsp), %xmm14
    vmulsd  %xmm14, %xmm12, %xmm12
    vmovsd  C_ONE(%rip), %xmm15
    vsubsd  %xmm14, %xmm15, %xmm15            # 1 - chi
    vmulsd  %xmm2, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm12, %xmm12            # right blended
    vmulsd  %xmm14, %xmm13, %xmm13
    vmovsd  C_ONE(%rip), %xmm15
    vsubsd  %xmm14, %xmm15, %xmm15
    vmulsd  %xmm2, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm13, %xmm13            # left blended
    # ---- TVD limiter: (R-s2)(s2-L) <= 0  ->  both = s2
    vsubsd  %xmm2, %xmm12, %xmm14             # R - s2
    vsubsd  %xmm13, %xmm2, %xmm15             # s2 - L
    vmulsd  %xmm15, %xmm14, %xmm15
    vcmpsd  $2, C_ZERO(%rip), %xmm15, %xmm15  # mask all-ones where prod <= 0
    vandpd  %xmm15, %xmm12, %xmm12            # R & mask
    vandnpd %xmm2, %xmm15, %xmm14             # ~mask & s2
    vorpd   %xmm14, %xmm12, %xmm12            # mask ? s2 : R
    vandpd  %xmm15, %xmm13, %xmm13            # L & mask
    vorpd   %xmm14, %xmm13, %xmm13            # mask ? s2 : L
    # ---- positivity floors
    cmpq    $0, %rax
    jne .Lnc_\@
    vmaxsd  SMALLDENS(%rsp), %xmm12, %xmm12
    vmaxsd  SMALLDENS(%rsp), %xmm13, %xmm13
.Lnc_\@:
    cmpq    $4, %rax
    jne .Lnp_\@
    vmaxsd  SMALLPRES(%rsp), %xmm12, %xmm12
    vmaxsd  SMALLPRES(%rsp), %xmm13, %xmm13
.Lnp_\@:
.if \which == 0
    vmovsd  %xmm12, \dst(%rsp,%rax,8)         # store right-face value
.else
    vmovsd  %xmm13, \dst(%rsp,%rax,8)         # store left-face value
.endif
    incq    %rax
    cmpq    $7, %rax
    jl .Lrc_\@
.endm

# ---------------------------------------------------------------------------
# CHECKZERO OFF : if value of that face-state slot is in (0, tiny), jump to
# .Lzero.  Clobbers xmm0, xmm1.
# ---------------------------------------------------------------------------
.macro CHECKZERO OFF
    vmovsd  \OFF(%rsp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jbe .Lczok_\@
    vmovsd  TINY(%rsp), %xmm1
    vcomisd %xmm1, %xmm0                      # v < tiny ?
    jb .Lzero
.Lczok_\@:
.endm

# ---------------------------------------------------------------------------
# CP5 S, D : copy 5 doubles S(%rsp) -> D(%rsp).  Clobbers xmm0.
# ---------------------------------------------------------------------------
.macro CP5 S, D
    vmovsd  \S+0(%rsp), %xmm0
    vmovsd  %xmm0, \D+0(%rsp)
    vmovsd  \S+8(%rsp), %xmm0
    vmovsd  %xmm0, \D+8(%rsp)
    vmovsd  \S+16(%rsp), %xmm0
    vmovsd  %xmm0, \D+16(%rsp)
    vmovsd  \S+24(%rsp), %xmm0
    vmovsd  %xmm0, \D+24(%rsp)
    vmovsd  \S+32(%rsp), %xmm0
    vmovsd  %xmm0, \D+32(%rsp)
.endm

# ---------------------------------------------------------------------------
# CALCSIDE SO, CO, FO : conserved vector and physical flux of the face state
# at \SO(%rsp) (7 doubles).  \CO, \FO are 5-double stack slots.  Clobbers
# xmm0-xmm7.
# ---------------------------------------------------------------------------
.macro CALCSIDE SO, CO, FO
    vmovsd  \SO+0(%rsp), %xmm0                # rho
    vmovsd  \SO+8(%rsp), %xmm1                # u
    vmovsd  \SO+16(%rsp), %xmm2               # v
    vmovsd  \SO+24(%rsp), %xmm3               # w
    vmovsd  \SO+32(%rsp), %xmm4               # p
    vmovsd  \SO+48(%rsp), %xmm5               # e
    vmulsd  %xmm1, %xmm1, %xmm6               # u^2
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6               # u^2+v^2+w^2
    vmulsd  %xmm0, %xmm6, %xmm7               # rho * ...
    vmulsd  C_HALF(%rip), %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7               # E
    vmovsd  %xmm0, \CO+0(%rsp)
    vmulsd  %xmm1, %xmm0, %xmm6               # rho*u
    vmovsd  %xmm6, \CO+8(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm6               # rho*v
    vmovsd  %xmm6, \CO+16(%rsp)
    vmulsd  %xmm3, %xmm0, %xmm6               # rho*w
    vmovsd  %xmm6, \CO+24(%rsp)
    vmovsd  %xmm7, \CO+32(%rsp)               # E
    vmovsd  \CO+8(%rsp), %xmm6                # rho*u
    vmovsd  %xmm6, \FO+0(%rsp)
    vmulsd  %xmm1, %xmm6, %xmm6               # rho*u^2
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, \FO+8(%rsp)
    vmovsd  \CO+8(%rsp), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6               # rho*u*v
    vmovsd  %xmm6, \FO+16(%rsp)
    vmovsd  \CO+8(%rsp), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6               # rho*u*w
    vmovsd  %xmm6, \FO+24(%rsp)
    vaddsd  %xmm4, %xmm7, %xmm7               # E + p
    vmulsd  %xmm1, %xmm7, %xmm7               # (E+p)*u
    vmovsd  %xmm7, \FO+32(%rsp)
.endm

# ---------------------------------------------------------------------------
# STAR SO, CO, FO, SLO : star-state flux of the chosen side for the HLLC
# solver.  Uses QS(%rsp) and PS(%rsp); \SLO is the side's wave speed slot.
# Writes the 5 flux components to FU(%rsp).  Clobbers xmm0-xmm7.
# ---------------------------------------------------------------------------
.macro STAR SO, CO, FO, SLO
    vmovsd  \SLO(%rsp), %xmm0                 # S
    vmovsd  QS(%rsp), %xmm1                   # qs
    vmovsd  \SO+8(%rsp), %xmm2                # u
    vsubsd  %xmm2, %xmm0, %xmm3               # S - u
    vsubsd  %xmm1, %xmm0, %xmm4               # S - qs
    vdivsd  %xmm4, %xmm3, %xmm3               # r
    vmovsd  \SO+0(%rsp), %xmm5                # rho
    vmulsd  %xmm3, %xmm5, %xmm5               # star0 = rho*r
    vsubsd  \CO+0(%rsp), %xmm5, %xmm6         # star0 - U0
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  \FO+0(%rsp), %xmm6, %xmm6
    vmovsd  %xmm6, FU+0(%rsp)
    vmulsd  %xmm1, %xmm5, %xmm6               # star1 = rho*r*qs
    vsubsd  \CO+8(%rsp), %xmm6, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  \FO+8(%rsp), %xmm7, %xmm7
    vmovsd  %xmm7, FU+8(%rsp)
    vmovsd  \SO+16(%rsp), %xmm6               # v
    vmulsd  %xmm5, %xmm6, %xmm6               # star2 = rho*r*v
    vsubsd  \CO+16(%rsp), %xmm6, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  \FO+16(%rsp), %xmm7, %xmm7
    vmovsd  %xmm7, FU+16(%rsp)
    vmovsd  \SO+24(%rsp), %xmm6               # w
    vmulsd  %xmm5, %xmm6, %xmm6               # star3 = rho*r*w
    vsubsd  \CO+24(%rsp), %xmm6, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  \FO+24(%rsp), %xmm7, %xmm7
    vmovsd  %xmm7, FU+24(%rsp)
    vmulsd  \CO+32(%rsp), %xmm3, %xmm6        # E*r
    vmovsd  PS(%rsp), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7               # ps*qs
    vmovsd  \SO+32(%rsp), %xmm5               # p
    vmulsd  %xmm2, %xmm5, %xmm5               # p*u
    vsubsd  %xmm5, %xmm7, %xmm7               # ps*qs - p*u
    vdivsd  %xmm4, %xmm7, %xmm7               # / (S - qs)
    vaddsd  %xmm7, %xmm6, %xmm6               # star4
    vmovsd  \CO+32(%rsp), %xmm5               # U4 = E
    vsubsd  %xmm5, %xmm6, %xmm6               # star4 - U4
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  \FO+32(%rsp), %xmm6, %xmm6
    vmovsd  %xmm6, FU+32(%rsp)
.endm

spark_faceflux:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $416, %rsp

    vmovsd %xmm0, TINY(%rsp)
    vmovsd %xmm1, SMALLDENS(%rsp)
    vmovsd %xmm2, SMALLPRES(%rsp)
    vmovsd %xmm3, CVISC(%rsp)
    movq  %rcx, HYBRID(%rsp)
    movq  %rdi, N(%rsp)
    movq  %r8, %r12                           # flux output pointer
    movq  %rdx, %r13                          # shock + f pointer
    leaq  168(%rsi), %r14                     # q + 56*(f+3): cell f-1 rho
    leaq  224(%rsi), %r15                     # q + 56*(f+4): cell f rho
    movq  %rdi, %rbx                          # n
    xorl  %ebp, %ebp                          # f = 0

.Lface:
    # ---- step 1: flattening coefficients of cells f-1 and f
    FLATTEN %r14, CHIL
    FLATTEN %r15, CHIR
    # ---- step 2: WENO-Z reconstruction
    RECON %r14, LEFTS, CHIL, 0                # right-face state of cell f-1
    RECON %r15, RIGHTS, CHIR, 1               # left-face state of cell f
    # ---- positivity pre-check of the Riemann solve
    CHECKZERO LEFTS+0
    CHECKZERO LEFTS+32
    CHECKZERO RIGHTS+0
    CHECKZERO RIGHTS+32
    # ---- sound speeds (Davis)
    vmovsd LEFTS+40(%rsp), %xmm0              # gammaL
    vmulsd LEFTS+32(%rsp), %xmm0, %xmm0
    vdivsd LEFTS+0(%rsp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0               # cL
    vmovsd RIGHTS+40(%rsp), %xmm1
    vmulsd RIGHTS+32(%rsp), %xmm1, %xmm1
    vdivsd RIGHTS+0(%rsp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1               # cR
    vmovsd LEFTS+8(%rsp), %xmm2               # uL
    vmovsd RIGHTS+8(%rsp), %xmm3              # uR
    vsubsd %xmm0, %xmm2, %xmm4                # uL - cL
    vsubsd %xmm1, %xmm3, %xmm5                # uR - cR
    vminsd %xmm5, %xmm4, %xmm4                # SL
    vmovsd %xmm4, FSL(%rsp)
    vaddsd %xmm0, %xmm2, %xmm6                # uL + cL
    vaddsd %xmm1, %xmm3, %xmm7                # uR + cR
    vmaxsd %xmm7, %xmm6, %xmm6                # SR
    vmovsd %xmm6, FSR(%rsp)
    # ---- conserved vectors and physical fluxes
    CALCSIDE LEFTS, UL, FL
    CALCSIDE RIGHTS, UR, FR
    # ---- solver selection
    cmpq $0, HYBRID(%rsp)
    je .Lhllc
    movq (%r13), %rax                         # shock[f]  (flag of cell f-1)
    orq  8(%r13), %rax                        # shock[f+1] (flag of cell f)
    jz  .Lhllc
    # ---- hybrid HLL
    vxorpd %xmm7, %xmm7, %xmm7
    vmovsd FSL(%rsp), %xmm8
    vcomisd %xmm7, %xmm8
    ja .LhyFL                                 # SL > 0 -> left flux
    vmovsd FSR(%rsp), %xmm9
    vcomisd %xmm7, %xmm9
    jb .LhyFR                                 # SR < 0 -> right flux
    vmovsd FSR(%rsp), %xmm0                   # SR
    vmovsd FSL(%rsp), %xmm1                   # SL
    vmulsd %xmm0, %xmm1, %xmm2                # SR*SL
    vsubsd %xmm1, %xmm0, %xmm3                # SR - SL
    xorl %eax, %eax
.Lhlloop:
    vmovsd FL(%rsp,%rax,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4                # SR*FL_i
    vmovsd FR(%rsp,%rax,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5                # SL*FR_i
    vsubsd %xmm5, %xmm4, %xmm4
    vmovsd UR(%rsp,%rax,8), %xmm5
    vsubsd UL(%rsp,%rax,8), %xmm5, %xmm5      # UR_i - UL_i
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vdivsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, FU(%rsp,%rax,8)
    incq %rax
    cmpq $5, %rax
    jl .Lhlloop
    jmp .Lvisc
.LhyFL:
    CP5 FL, FU
    jmp .Lvisc
.LhyFR:
    CP5 FR, FU
    jmp .Lvisc
    # ---- HLLC
.Lhllc:
    vxorpd %xmm7, %xmm7, %xmm7
    vmovsd FSL(%rsp), %xmm8
    vcomisd %xmm7, %xmm8
    jae .LncFL                                # SL >= 0 -> left flux
    vmovsd FSR(%rsp), %xmm0                   # SR
    vmovsd FSL(%rsp), %xmm1                   # SL
    vmovsd RIGHTS+8(%rsp), %xmm2              # uR
    vmovsd LEFTS+8(%rsp), %xmm3               # uL
    vsubsd %xmm2, %xmm0, %xmm4                # SR - uR
    vsubsd %xmm3, %xmm1, %xmm5                # SL - uL
    vmovsd RIGHTS+0(%rsp), %xmm6              # rhoR
    vmulsd %xmm4, %xmm6, %xmm8                # rhoR (SR-uR)
    vmovsd LEFTS+0(%rsp), %xmm6               # rhoL
    vmulsd %xmm5, %xmm6, %xmm9                # rhoL (SL-uL)
    vsubsd %xmm9, %xmm8, %xmm8                # denominator
    vmovsd RIGHTS+0(%rsp), %xmm6              # rhoR
    vmulsd %xmm2, %xmm6, %xmm6                # rhoR*uR
    vmulsd %xmm4, %xmm6, %xmm6
    vmovsd LEFTS+0(%rsp), %xmm7               # rhoL
    vmulsd %xmm3, %xmm7, %xmm7                # rhoL*uL
    vmulsd %xmm5, %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vaddsd LEFTS+32(%rsp), %xmm6, %xmm6       # + pL
    vsubsd RIGHTS+32(%rsp), %xmm6, %xmm6      # - pR
    vdivsd %xmm8, %xmm6, %xmm6                # qs
    vmovsd %xmm6, QS(%rsp)
    vmovsd LEFTS+0(%rsp), %xmm7               # rhoL
    vmulsd %xmm5, %xmm7, %xmm7                # rhoL (SL-uL)
    vsubsd %xmm3, %xmm6, %xmm10               # qs - uL
    vmulsd %xmm10, %xmm7, %xmm7
    vaddsd LEFTS+32(%rsp), %xmm7, %xmm7       # ps
    vmovsd %xmm7, PS(%rsp)
    vxorpd %xmm11, %xmm11, %xmm11
    vcomisd %xmm11, %xmm6                     # qs >= 0 ?
    jae .LstarL
    vcomisd %xmm11, %xmm0                     # SR >= 0 ?
    jae .LstarR
    jmp .LncFR                                # SR < 0 -> right flux
.LstarL:
    STAR LEFTS, UL, FL, FSL
    jmp .Lvisc
.LstarR:
    STAR RIGHTS, UR, FR, FSR
    jmp .Lvisc
.LncFL:
    CP5 FL, FU
    jmp .Lvisc
.LncFR:
    CP5 FR, FU
    jmp .Lvisc
    # ---- step 3 flux is zero
.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, FU+0(%rsp)
    vmovsd %xmm0, FU+8(%rsp)
    vmovsd %xmm0, FU+16(%rsp)
    vmovsd %xmm0, FU+24(%rsp)
    vmovsd %xmm0, FU+32(%rsp)
    # fall through
    # ---- step 4: artificial viscosity (always applied)
.Lvisc:
    vmovsd 8(%r14), %xmm0                     # uA
    vsubsd 8(%r15), %xmm0, %xmm0              # uA - uB
    vmaxsd C_ZERO(%rip), %xmm0, %xmm0
    vmulsd CVISC(%rsp), %xmm0, %xmm0          # nu
    # mass
    vmovsd (%r14), %xmm1
    vsubsd (%r15), %xmm1, %xmm1               # rhoA - rhoB
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd FU+0(%rsp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12)
    # x-momentum
    vmovsd (%r14), %xmm1
    vmulsd 8(%r14), %xmm1, %xmm1              # rhoA*uA
    vmovsd (%r15), %xmm3
    vmulsd 8(%r15), %xmm3, %xmm3              # rhoB*uB
    vsubsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd FU+8(%rsp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 8(%r12)
    # y-momentum
    vmovsd (%r14), %xmm1
    vmulsd 16(%r14), %xmm1, %xmm1
    vmovsd (%r15), %xmm3
    vmulsd 16(%r15), %xmm3, %xmm3
    vsubsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd FU+16(%rsp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 16(%r12)
    # z-momentum
    vmovsd (%r14), %xmm1
    vmulsd 24(%r14), %xmm1, %xmm1
    vmovsd (%r15), %xmm3
    vmulsd 24(%r15), %xmm3, %xmm3
    vsubsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd FU+24(%rsp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 24(%r12)
    # energy: E = rho*(u^2+v^2+w^2)/2 + e
    vmovsd 8(%r14), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vmovsd 16(%r14), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd 24(%r14), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%r14), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmulsd C_HALF(%rip), %xmm2, %xmm2
    vaddsd 48(%r14), %xmm2, %xmm2             # EA
    vmovsd 8(%r15), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vmovsd 16(%r15), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd 24(%r15), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd (%r15), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmulsd C_HALF(%rip), %xmm4, %xmm4
    vaddsd 48(%r15), %xmm4, %xmm4             # EB
    vsubsd %xmm4, %xmm2, %xmm2                # EA - EB
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd FU+32(%rsp), %xmm1
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, 32(%r12)
    # ---- advance
    addq $56, %r14
    addq $56, %r15
    addq $40, %r12
    addq $8, %r13
    incq %rbp
    cmpq %rbx, %rbp
    jle .Lface

    addq $416, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .note.GNU-stack,"",@progbits
