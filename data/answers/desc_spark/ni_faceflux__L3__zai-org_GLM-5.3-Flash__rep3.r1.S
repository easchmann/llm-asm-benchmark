# ni_faceflux: WENO5 reconstruction + flattening + exact/hybrid Riemann solver
# + linear viscosity, GNU as, AT&T syntax, x86-64 System V.
#
# rdi   = n
# rsi   = q     (7 doubles per cell, cells -3..n+2)
# rdx   = shock (longs, cells -1..n)
# rcx   = hybrid
# xmm0  = tiny
# xmm1  = smalldens
# xmm2  = smallpres
# xmm3  = cvisc
# r8    = flux  (5 doubles per face, faces 0..n)

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# ---- stack slot offsets -------------------------------------------------
    .set COF,    0          # flattening coefficient of current cell
    .set PV,     8          # right-face state of previous cell (7 doubles)
    .set CUR,    64         # left-face state of current cell   (7 doubles)
    .set NXS,    120        # right-face state of current cell  (7 doubles)
    .set WSL,    176        # left side block
    .set WSR,    320        # right side block
    .set SLo,    464        # SL
    .set SRo,    472        # SR
    .set MLo,    480        # mL
    .set MRo,    488        # mR
    .set QSo,    496        # qs
    .set PSo,    504        # ps
    .set TINY,   520
    .set SDENS,  528
    .set SPRES,  536
    .set CVISC,  544
    .set LOCALS, 552

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
.Lc16:                      # 1/6
    .double 0.16666666666666666
.Lc1312:                    # 13/12
    .double 1.0833333333333333
.Lc025:
    .double 0.25
.Leps36:
    .double 1e-36
.Leps99:
    .double 1e-99
.Lw01:
    .double 0.10
.Lw06:
    .double 0.60
.Lw03:
    .double 0.30
.La085:
    .double 0.85
.La010:
    .double 0.10
.La075:
    .double 0.75
.La050:
    .double 0.50

    .text

# ---------------------------------------------------------------------------
# FLAT B, C : flattening coefficient for a cell whose sample-0 (cell c)
#             addressing base displacement is B (relative to (%rsi,%r11,1),
#             r11 = 56*f);  B=112 -> cell f-1 (-1 pre-loop), B=168 -> cell f.
#             Result stored to C(%rsp).
# ---------------------------------------------------------------------------
.macro FLAT B, C
    # d = |P[c+1] - P[c-1]|
    movsd \B+88(%rsi,%r11,1), %xmm0
    movsd \B-24(%rsi,%r11,1), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs(%rip), %xmm0
    movsd %xmm0, %xmm4                  # save d
    # denom = max(|P[c+2]-P[c-2]|, 1e-99)
    movsd \B+144(%rsi,%r11,1), %xmm2
    movsd \B-80(%rsi,%r11,1), %xmm3
    subsd %xmm3, %xmm2
    andpd .Labs(%rip), %xmm2
    movsd .Leps99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    divsd %xmm2, %xmm0                  # b
    # z = d / (gam[c]*P[c])
    movsd \B+40(%rsi,%r11,1), %xmm5     # gamma of cell c
    movsd \B+32(%rsi,%r11,1), %xmm6     # pressure of cell c
    mulsd %xmm6, %xmm5
    divsd %xmm5, %xmm4                  # z
    # flatten only if u[c+1] < u[c]
    movsd \B+64(%rsi,%r11,1), %xmm1     # u[c+1]
    movsd \B+8(%rsi,%r11,1), %xmm2      # u[c]
    comisd %xmm2, %xmm1
    jae .Lnosh\@
    # t1 = clamp((0.85-b)/0.10, 0, 1)
    movsd .La085(%rip), %xmm3
    subsd %xmm0, %xmm3
    divsd .La010(%rip), %xmm3
    movsd .Lzero(%rip), %xmm7
    maxsd %xmm7, %xmm3
    movsd .Lone(%rip), %xmm7
    minsd %xmm7, %xmm3
    # t2 = min((0.75-z)/0.50, 1)
    movsd .La075(%rip), %xmm5
    subsd %xmm4, %xmm5
    divsd .La050(%rip), %xmm5
    minsd %xmm7, %xmm5
    # coef = max(t1,t2) capped at 1
    maxsd %xmm5, %xmm3
    minsd %xmm7, %xmm3
    movsd %xmm3, \C(%rsp)
    jmp .Lfdone\@
.Lnosh\@:
    movsd .Lone(%rip), %xmm3
    movsd %xmm3, \C(%rsp)
.Lfdone\@:
.endm

# ---------------------------------------------------------------------------
# RECON B, v, C, LS, RS : WENO5 reconstruction of variable v for one cell
#   (sample base displacement B), right face value -> RS(%rsp),
#   left face value -> LS(%rsp); mixing with coefficient C(%rsp),
#   monotonicity check, density/pressure floors.
#   xmm0..xmm4 = s0..s4 (cells c-2..c+2)
# ---------------------------------------------------------------------------
.macro RECON B, v, C, LS, RS
    movsd \B-112+8*\v(%rsi,%r11,1), %xmm0    # s0
    movsd \B-56+8*\v(%rsi,%r11,1), %xmm1     # s1
    movsd \B+8*\v(%rsi,%r11,1), %xmm2        # s2 (cell value)
    movsd \B+56+8*\v(%rsi,%r11,1), %xmm3     # s3
    movsd \B+112+8*\v(%rsi,%r11,1), %xmm4    # s4
    # b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2
    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5                       # 2s1
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1312(%rip), %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7                       # 2s1
    movsd %xmm7, %xmm8
    addsd %xmm8, %xmm8                       # 4s1
    movsd %xmm0, %xmm5
    subsd %xmm8, %xmm5                       # s0-4s1
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8                       # 3s2
    addsd %xmm8, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc025(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, %xmm8                       # b1
    # b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5                       # 2s2
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1312(%rip), %xmm6
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5                       # s1-s3
    mulsd %xmm5, %xmm5
    mulsd .Lc025(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, %xmm9                       # b2
    # b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2
    movsd %xmm3, %xmm5
    addsd %xmm3, %xmm5                       # 2s3
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1312(%rip), %xmm6
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    addsd %xmm2, %xmm5                       # 3s2
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7                       # 4s3
    subsd %xmm7, %xmm5                       # 3s2-4s3
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc025(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, %xmm10                      # b3
    # tau = |b1-b3|
    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .Labs(%rip), %xmm11
    # c1..c3 = 1 + tau/(b_k + 1e-36)
    movsd %xmm8, %xmm5
    addsd .Leps36(%rip), %xmm5
    movsd %xmm11, %xmm12
    divsd %xmm5, %xmm12
    addsd .Lone(%rip), %xmm12
    movsd %xmm9, %xmm5
    addsd .Leps36(%rip), %xmm5
    movsd %xmm11, %xmm13
    divsd %xmm5, %xmm13
    addsd .Lone(%rip), %xmm13
    movsd %xmm10, %xmm5
    addsd .Leps36(%rip), %xmm5
    movsd %xmm11, %xmm14
    divsd %xmm5, %xmm14
    addsd .Lone(%rip), %xmm14
    # ---- right face : weights 0.1c1, 0.6c2, 0.3c3 ----
    movsd .Lw01(%rip), %xmm5
    mulsd %xmm12, %xmm5
    movsd .Lw06(%rip), %xmm6
    mulsd %xmm13, %xmm6
    movsd .Lw03(%rip), %xmm7
    mulsd %xmm14, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    # p1 = (2s0-7s1+11s2)/6
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9                       # 2s0
    movsd %xmm1, %xmm10
    addsd %xmm1, %xmm10                      # 2s1
    movsd %xmm10, %xmm11
    addsd %xmm11, %xmm11                     # 4s1
    addsd %xmm10, %xmm11                     # 6s1
    addsd %xmm1, %xmm11                      # 7s1
    subsd %xmm11, %xmm9
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10                      # 2s2
    movsd %xmm10, %xmm11
    addsd %xmm11, %xmm11                     # 4s2
    addsd %xmm11, %xmm11                     # 8s2
    addsd %xmm10, %xmm11                     # 10s2
    addsd %xmm2, %xmm11                      # 11s2
    addsd %xmm11, %xmm9
    mulsd .Lc16(%rip), %xmm9
    movsd %xmm5, %xmm15
    mulsd %xmm9, %xmm15                      # w1*p1
    # p2 = (-s1+5s2+2s3)/6
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9                       # 2s2
    movsd %xmm9, %xmm10
    addsd %xmm10, %xmm10                     # 4s2
    addsd %xmm2, %xmm10                      # 5s2
    subsd %xmm1, %xmm10
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9                       # 2s3
    addsd %xmm9, %xmm10
    mulsd .Lc16(%rip), %xmm10
    mulsd %xmm10, %xmm6
    addsd %xmm6, %xmm15
    # p3 = (2s2+5s3-s4)/6
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9                       # 2s2
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10                      # 2s3
    movsd %xmm10, %xmm11
    addsd %xmm11, %xmm11                     # 4s3
    addsd %xmm3, %xmm11                      # 5s3
    addsd %xmm9, %xmm11
    subsd %xmm4, %xmm11
    mulsd .Lc16(%rip), %xmm11
    mulsd %xmm11, %xmm7
    addsd %xmm7, %xmm15                      # right face value
    # ---- left face : weights 0.3c1, 0.6c2, 0.1c3 ----
    movsd .Lw03(%rip), %xmm5
    mulsd %xmm12, %xmm5
    movsd .Lw06(%rip), %xmm6
    mulsd %xmm13, %xmm6
    movsd .Lw01(%rip), %xmm7
    mulsd %xmm14, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    # q1 = (-s0+5s1+2s2)/6
    movsd %xmm1, %xmm9
    addsd %xmm1, %xmm9                       # 2s1
    movsd %xmm9, %xmm10
    addsd %xmm10, %xmm10                     # 4s1
    addsd %xmm1, %xmm10                      # 5s1
    subsd %xmm0, %xmm10
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9                       # 2s2
    addsd %xmm9, %xmm10
    mulsd .Lc16(%rip), %xmm10
    movsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11                     # w1*q1
    # q2 = (2s1+5s2-s3)/6
    movsd %xmm1, %xmm9
    addsd %xmm1, %xmm9                       # 2s1
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10                      # 2s2
    movsd %xmm10, %xmm8
    addsd %xmm8, %xmm8                       # 4s2
    addsd %xmm2, %xmm8                       # 5s2
    addsd %xmm9, %xmm8
    subsd %xmm3, %xmm8
    mulsd .Lc16(%rip), %xmm8
    mulsd %xmm8, %xmm6
    addsd %xmm6, %xmm11
    # q3 = (11s2-7s3+2s4)/6
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9                       # 2s2
    movsd %xmm9, %xmm8
    addsd %xmm8, %xmm8                       # 4s2
    addsd %xmm8, %xmm8                       # 8s2
    addsd %xmm9, %xmm8                       # 10s2
    addsd %xmm2, %xmm8                       # 11s2
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9                       # 2s3
    movsd %xmm9, %xmm10
    addsd %xmm10, %xmm10                     # 4s3
    addsd %xmm9, %xmm10                      # 6s3
    addsd %xmm3, %xmm10                      # 7s3
    subsd %xmm10, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8                       # +2s4
    mulsd .Lc16(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm11                      # left face value
    # ---- mix with cell value: value = coef*value + (1-coef)*s2 ----
    movsd \C(%rsp), %xmm5
    movsd .Lone(%rip), %xmm6
    subsd %xmm5, %xmm6                       # 1-coef
    mulsd %xmm5, %xmm15
    mulsd %xmm5, %xmm11
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm15                      # mixed right
    addsd %xmm6, %xmm11                      # mixed left
    # ---- if (R-s2)*(s2-L) <= 0 -> both = s2 ----
    movsd %xmm15, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm11, %xmm6
    mulsd %xmm6, %xmm5
    movsd .Lzero(%rip), %xmm7
    comisd %xmm7, %xmm5
    ja .Lmono\@
    movsd %xmm2, %xmm15
    movsd %xmm2, %xmm11
.Lmono\@:
    # ---- floors ----
.if \v==0
    movsd SDENS(%rsp), %xmm5
    maxsd %xmm5, %xmm15
    maxsd %xmm5, %xmm11
.endif
.if \v==4
    movsd SPRES(%rsp), %xmm5
    maxsd %xmm5, %xmm15
    maxsd %xmm5, %xmm11
.endif
    movsd %xmm11, \LS(%rsp)
    movsd %xmm15, \RS(%rsp)
.endm

# all 7 variables of one cell
.macro CELLRECON B
    RECON \B, 0, COF, 64, 120
    RECON \B, 1, COF, 72, 128
    RECON \B, 2, COF, 80, 136
    RECON \B, 3, COF, 88, 144
    RECON \B, 4, COF, 96, 152
    RECON \B, 5, COF, 104, 160
    RECON \B, 6, COF, 112, 168
.endm

# copy current cell's right state (NXS) to previous slot (PV)
.macro CPYNP
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
.endm

# ---------------------------------------------------------------------------
# RSIDE SB, BB : build conserved vector / physical flux for a face-side.
#   State (rho,u,v,w,p,gam,e) at SB..SB+56 on stack; results to block BB:
#     +0 rho +8 u +16 vy +24 vz +32 p +40 cs +48 E
#     +56..+88 U[0..4], +104..+136 F[0..4]
# ---------------------------------------------------------------------------
.macro RSIDE SB, BB
    movsd \SB(%rsp), %xmm1                   # rho
    movsd \SB+8(%rsp), %xmm2                 # u
    movsd \SB+16(%rsp), %xmm3                # vy
    movsd \SB+24(%rsp), %xmm4                # vz
    movsd \SB+32(%rsp), %xmm5                # p
    movsd \SB+40(%rsp), %xmm6                # gam
    movsd \SB+48(%rsp), %xmm0                # e
    # sound speed sqrt(gam*p/rho)
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm1, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, \BB+40(%rsp)
    movsd %xmm1, \BB(%rsp)
    movsd %xmm2, \BB+8(%rsp)
    movsd %xmm3, \BB+16(%rsp)
    movsd %xmm4, \BB+24(%rsp)
    movsd %xmm5, \BB+32(%rsp)
    # U0 = rho
    movsd %xmm1, \BB+56(%rsp)
    # U1 = rho*u ; F0 = U1
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, \BB+64(%rsp)
    movsd %xmm7, \BB+104(%rsp)
    # U2 = rho*vy ; F2 = U2*u
    movsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, \BB+72(%rsp)
    mulsd %xmm2, %xmm7
    movsd %xmm7, \BB+120(%rsp)
    # U3 = rho*vz ; F3 = U3*u
    movsd %xmm1, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm7, \BB+80(%rsp)
    mulsd %xmm2, %xmm7
    movsd %xmm7, \BB+128(%rsp)
    # U4 = 0.5*rho*(u^2+v^2+w^2)+e ; E = U4
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm7
    mulsd .Lhalf(%rip), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, \BB+88(%rsp)
    movsd %xmm7, \BB+48(%rsp)
    # F1 = U1*u + p ; F4 = (U4+p)*u
    addsd %xmm5, %xmm7
    movsd \BB+64(%rsp), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm5, %xmm9
    movsd %xmm9, \BB+112(%rsp)
    mulsd %xmm2, %xmm7
    movsd %xmm7, \BB+136(%rsp)
.endm

ni_faceflux:
    push %rbx
    push %r13
    push %r14
    push %r15
    sub  $LOCALS, %rsp
    mov  %rdi, %r14                          # n
    mov  %rcx, %r13                          # hybrid
    movsd %xmm0, TINY(%rsp)
    movsd %xmm1, SDENS(%rsp)
    movsd %xmm2, SPRES(%rsp)
    movsd %xmm3, CVISC(%rsp)
    xor  %ebx, %ebx                          # f = 0
    xor  %r11d, %r11d                        # r11 = 56*f
    xor  %r9d, %r9d                          # r9  = 40*f

    # ---- cell -1 (with r11 = 0, base displacement 112) ----
    FLAT 112, COF
    CELLRECON 112
    CPYNP

.Lloop:
    # ---- step 1 + 2 for cell f ----
    FLAT 168, COF
    CELLRECON 168

    # ---- step 3 : tiny check on min(rhoL,pL,rhoR,pR) ----
    movsd 8(%rsp), %xmm0                    # rhoL
    movsd 40(%rsp), %xmm1                   # pL
    movsd 64(%rsp), %xmm2                   # rhoR
    movsd 96(%rsp), %xmm3                   # pR
    minsd %xmm1, %xmm0
    minsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    comisd TINY(%rsp), %xmm0
    jb .Lzf

    RSIDE 8, 176                            # left side  (cell f-1, right face)
    RSIDE 64, 320                           # right side (cell f,   left  face)

    # SL = min(uL-csL, uR-csR), SR = max(uL+csL, uR+csR)
    movsd 184(%rsp), %xmm0
    subsd 216(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    subsd 360(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SLo(%rsp)
    movsd 184(%rsp), %xmm2
    addsd 216(%rsp), %xmm2
    movsd 328(%rsp), %xmm3
    addsd 360(%rsp), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm2, SRo(%rsp)

    test %r13, %r13                         # hybrid?
    jz .Lhllc
    mov (%rdx,%rbx,8), %rax                 # shock[f]   (cell f-1)
    or  8(%rdx,%rbx,8), %rax                # shock[f+1] (cell f)
    jz  .Lhllc

    # ---------- hybrid : SL > 0 -> left flux, SR < 0 -> right flux,
    #                     otherwise HLL blend ----------
    movsd SLo(%rsp), %xmm0
    comisd .Lzero(%rip), %xmm0
    ja  .LuseL
    movsd SRo(%rsp), %xmm0
    comisd .Lzero(%rip), %xmm0
    jb  .LuseR

    # ---------- hybrid HLL blend ----------
    movsd SRo(%rsp), %xmm0                  # SR
    movsd SLo(%rsp), %xmm2                  # SL
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3                      # SR*SL
    movsd %xmm0, %xmm4
    subsd %xmm2, %xmm4                      # SR-SL
    # i = 0
    movsd 280(%rsp), %xmm5                  # FL0
    mulsd %xmm0, %xmm5
    movsd 424(%rsp), %xmm6                  # FR0
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd 376(%rsp), %xmm6                  # UR0
    subsd 232(%rsp), %xmm6                  # - UL0
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 0(%r8,%r9,1)
    # i = 1
    movsd 288(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    movsd 432(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd 384(%rsp), %xmm6
    subsd 240(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 8(%r8,%r9,1)
    # i = 2
    movsd 296(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    movsd 440(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd 392(%rsp), %xmm6
    subsd 248(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 16(%r8,%r9,1)
    # i = 3
    movsd 304(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    movsd 448(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd 400(%rsp), %xmm6
    subsd 256(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 24(%r8,%r9,1)
    # i = 4
    movsd 312(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    movsd 456(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd 408(%rsp), %xmm6
    subsd 264(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 32(%r8,%r9,1)
    jmp .Lvisc

.Lzf:
    xorps %xmm0, %xmm0
    movsd %xmm0, 0(%r8,%r9,1)
    movsd %xmm0, 8(%r8,%r9,1)
    movsd %xmm0, 16(%r8,%r9,1)
    movsd %xmm0, 24(%r8,%r9,1)
    movsd %xmm0, 32(%r8,%r9,1)
    jmp .Lvisc

.Lhllc:
    movsd SLo(%rsp), %xmm0
    movsd .Lzero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jae .LuseL                              # SL >= 0 -> left flux
    movsd SRo(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb  .LuseR                              # SR < 0 -> right flux
    # ---- star region ----
    # mL = rhoL*(SL-uL)
    movsd SLo(%rsp), %xmm2
    movsd 184(%rsp), %xmm3                  # uL
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd 176(%rsp), %xmm4
    movsd %xmm4, MLo(%rsp)
    # mR = rhoR*(SR-uR)
    movsd SRo(%rsp), %xmm0
    movsd 328(%rsp), %xmm3                  # uR
    movsd %xmm0, %xmm5
    subsd %xmm3, %xmm5
    mulsd 320(%rsp), %xmm5
    movsd %xmm5, MRo(%rsp)
    # qs = (mR*uR - mL*uL + pL - pR)/(mR - mL)
    movsd %xmm5, %xmm6
    mulsd 328(%rsp), %xmm6
    movsd %xmm4, %xmm7
    mulsd 184(%rsp), %xmm7
    subsd %xmm7, %xmm6
    addsd 208(%rsp), %xmm6                  # +pL
    subsd 352(%rsp), %xmm6                  # -pR
    movsd %xmm5, %xmm9
    subsd %xmm4, %xmm9
    divsd %xmm9, %xmm6
    movsd %xmm6, QSo(%rsp)
    # ps = mL*(qs-uL) + pL
    movsd %xmm6, %xmm7
    subsd 184(%rsp), %xmm7
    mulsd %xmm4, %xmm7
    addsd 208(%rsp), %xmm7
    movsd %xmm7, PSo(%rsp)
    # choose side
    comisd %xmm1, %xmm6                     # qs >= 0 ?
    jae .LpickL
    lea 320(%rsp), %r15
    movsd SRo(%rsp), %xmm12
    jmp .Lpickdone
.LpickL:
    lea 176(%rsp), %r15
    movsd SLo(%rsp), %xmm12
.Lpickdone:
    # k = S - u ; d = S - qs
    movsd %xmm12, %xmm13
    subsd 8(%r15), %xmm13
    movsd %xmm12, %xmm14
    subsd QSo(%rsp), %xmm14
    # ---- mass ----
    movsd (%r15), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0                     # star0 = rho*k/d
    movsd %xmm0, %xmm10
    subsd (%r15), %xmm0
    mulsd %xmm12, %xmm0
    addsd 104(%r15), %xmm0
    movsd %xmm0, 0(%r8,%r9,1)
    # ---- x-momentum : star1 = star0*qs ----
    movsd %xmm10, %xmm0
    mulsd QSo(%rsp), %xmm0
    subsd 64(%r15), %xmm0
    mulsd %xmm12, %xmm0
    addsd 112(%r15), %xmm0
    movsd %xmm0, 8(%r8,%r9,1)
    # ---- y-momentum : star2 = U2*k/d ----
    movsd 72(%r15), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    subsd 72(%r15), %xmm0
    mulsd %xmm12, %xmm0
    addsd 120(%r15), %xmm0
    movsd %xmm0, 16(%r8,%r9,1)
    # ---- z-momentum : star3 = U3*k/d ----
    movsd 80(%r15), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    subsd 80(%r15), %xmm0
    mulsd %xmm12, %xmm0
    addsd 128(%r15), %xmm0
    movsd %xmm0, 24(%r8,%r9,1)
    # ---- energy : star4 = (E*k + ps*qs - p*u)/d ----
    movsd 48(%r15), %xmm0
    mulsd %xmm13, %xmm0
    movsd PSo(%rsp), %xmm1
    mulsd QSo(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r15), %xmm1
    mulsd 8(%r15), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    subsd 88(%r15), %xmm0
    mulsd %xmm12, %xmm0
    addsd 136(%r15), %xmm0
    movsd %xmm0, 32(%r8,%r9,1)
    jmp .Lvisc

.LuseL:
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 0(%r8,%r9,1)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 8(%r8,%r9,1)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 16(%r8,%r9,1)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 24(%r8,%r9,1)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 32(%r8,%r9,1)
    jmp .Lvisc

.LuseR:
    movsd 424(%rsp), %xmm0
    movsd %xmm0, 0(%r8,%r9,1)
    movsd 432(%rsp), %xmm0
    movsd %xmm0, 8(%r8,%r9,1)
    movsd 440(%rsp), %xmm0
    movsd %xmm0, 16(%r8,%r9,1)
    movsd 448(%rsp), %xmm0
    movsd %xmm0, 24(%r8,%r9,1)
    movsd 456(%rsp), %xmm0
    movsd %xmm0, 32(%r8,%r9,1)

.Lvisc:
    # ---- step 4 : viscosity (only if cvisc != 0) ----
    movsd CVISC(%rsp), %xmm0
    comisd .Lzero(%rip), %xmm0
    je .Lviscend
    # nu = cvisc * max(uA-uB, 0)
    movsd .Lzero(%rip), %xmm1
    movsd 120(%rsi,%r11,1), %xmm2           # uA
    subsd 176(%rsi,%r11,1), %xmm2           # -uB
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2                      # nu
    # mass
    movsd 112(%rsi,%r11,1), %xmm4           # rhoA
    subsd 168(%rsi,%r11,1), %xmm4           # -rhoB
    mulsd %xmm2, %xmm4
    movsd 0(%r8,%r9,1), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 0(%r8,%r9,1)
    # x-momentum
    movsd 112(%rsi,%r11,1), %xmm4
    mulsd 120(%rsi,%r11,1), %xmm4           # rhoA*uA
    movsd 168(%rsi,%r11,1), %xmm5
    mulsd 176(%rsi,%r11,1), %xmm5           # rhoB*uB
    subsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    movsd 8(%r8,%r9,1), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r8,%r9,1)
    # y-momentum
    movsd 112(%rsi,%r11,1), %xmm4
    mulsd 128(%rsi,%r11,1), %xmm4           # rhoA*vyA
    movsd 168(%rsi,%r11,1), %xmm5
    mulsd 184(%rsi,%r11,1), %xmm5           # rhoB*vyB
    subsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    movsd 16(%r8,%r9,1), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 16(%r8,%r9,1)
    # z-momentum
    movsd 112(%rsi,%r11,1), %xmm4
    mulsd 136(%rsi,%r11,1), %xmm4           # rhoA*vzA
    movsd 168(%rsi,%r11,1), %xmm5
    mulsd 192(%rsi,%r11,1), %xmm5           # rhoB*vzB
    subsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    movsd 24(%r8,%r9,1), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 24(%r8,%r9,1)
    # energy
    movsd 120(%rsi,%r11,1), %xmm4
    mulsd 120(%rsi,%r11,1), %xmm4           # uA^2
    movsd 128(%rsi,%r11,1), %xmm7
    mulsd 128(%rsi,%r11,1), %xmm7
    addsd %xmm7, %xmm4
    movsd 136(%rsi,%r11,1), %xmm7
    mulsd 136(%rsi,%r11,1), %xmm7
    addsd %xmm7, %xmm4
    mulsd .Lhalf(%rip), %xmm4
    mulsd 112(%rsi,%r11,1), %xmm4           # *rhoA
    addsd 160(%rsi,%r11,1), %xmm4           # +eA
    movsd 176(%rsi,%r11,1), %xmm5
    mulsd 176(%rsi,%r11,1), %xmm5           # uB^2
    movsd 184(%rsi,%r11,1), %xmm7
    mulsd 184(%rsi,%r11,1), %xmm7
    addsd %xmm7, %xmm5
    movsd 192(%rsi,%r11,1), %xmm7
    mulsd 192(%rsi,%r11,1), %xmm7
    addsd %xmm7, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    mulsd 168(%rsi,%r11,1), %xmm5           # *rhoB
    addsd 216(%rsi,%r11,1), %xmm5           # +eB
    subsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    movsd 32(%r8,%r9,1), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 32(%r8,%r9,1)
.Lviscend:
    # ---- advance to next face ----
    CPYNP                                   # PV <- right state of cell f
    add  $56, %r11
    add  $40, %r9
    add  $1, %rbx
    cmp  %r14, %rbx
    jle  .Lloop

    add  $LOCALS, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %rbx
    ret

    .size ni_faceflux, .-ni_faceflux
