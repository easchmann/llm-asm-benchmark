# spark_faceflux - WENO-Z face states + HLLC/HLL Riemann flux + artificial viscosity
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses SSE2/AVX scalar double ops (128-bit, no AVX-512).
#
# Cell i of q begins at byte 56*(i+4); the 7 variables (rho,u,v,w,p,gamma,re)
# are consecutive doubles within a cell.  For a fixed variable k, the five
# stencil cells c-2..c+2 are therefore 56 bytes apart - this is how the WENO
# loads below are indexed (rax advances 8 bytes per variable).

    .section .rodata
    .align 16
.Lcabs:    .quad   0x7fffffffffffffff     # abs mask (low lane)
    .align 8
.Lc1312:   .double 1.0833333333333333     # 13/12
.Lc025:    .double 0.25
.Lceps36:  .double 1e-36
.Lcone:    .double 1.0
.Lcd6:     .double 6.0
.Lcd7:     .double 7.0
.Lcd11:    .double 11.0
.Lcd5:     .double 5.0
.Lcw1:     .double 0.1
.Lcw2:     .double 0.6
.Lcw3:     .double 0.3
.Lce99:    .double 1e-99
.Lc085:    .double 0.85
.Lc075:    .double 0.75
.Lchalf:   .double 0.5
.Lczero:   .double 0.0

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

# ---- stack frame offsets (bytes, relative to %rsp) ----
    .set FB,     0        # flux F buffer (5 doubles)
    .set ULO,    40       # U_L (5 doubles)
    .set FLO,    80       # F_L (5 doubles)
    .set URO,    120      # U_R (5 doubles)
    .set FRO,    160      # F_R (5 doubles)
    .set LEFTO,  200      # left[c]  face state (7 doubles)
    .set RCURO,  256      # right[c] face state (7 doubles)
    .set RPREVO, 312      # right[c-1] face state (7 doubles)
    .set SVALs,  368      # chosen star speed S
    .set QSs,    376      # qs
    .set PSs,    384      # ps
    .set SLs,    392
    .set SRs,    400
    .set CVs,    408      # cvisc
    .set TINYs,  416
    .set SDs,    424      # smalldens
    .set SPs,    432      # smallpres
    .set HYBs,   440      # hybrid
    .set CD1s,   448      # (0.85 - 0.75) computed at runtime
    .set FRAMESZ, 504

# ---- macros ----

# flattening step for one j (joff = byte offset of cell j from cell c)
.macro FLATSTEP jo
    vmovsd    \jo+88(%r12), %xmm0          # p[j+1]
    vmovsd    \jo-24(%r12), %xmm1          # p[j-1]
    vsubsd    %xmm1, %xmm0, %xmm0
    vandpd    .Lcabs(%rip), %xmm0, %xmm0   # d1
    vmovsd    \jo+144(%r12), %xmm1         # p[j+2]
    vmovsd    \jo-80(%r12), %xmm2          # p[j-2]
    vsubsd    %xmm2, %xmm1, %xmm1
    vandpd    .Lcabs(%rip), %xmm1, %xmm1   # d2
    vmaxsd    .Lce99(%rip), %xmm1, %xmm1   # max(d2,1e-99)
    vdivsd    %xmm1, %xmm0, %xmm1          # beta
    vmovsd    \jo+40(%r12), %xmm2          # gamma[j]
    vmovsd    \jo+32(%r12), %xmm3          # p[j]
    vmulsd    %xmm3, %xmm2, %xmm2
    vdivsd    %xmm2, %xmm0, %xmm3          # z = d1/(gamma*p)
    vmovsd    .Lc085(%rip), %xmm4
    vsubsd    %xmm1, %xmm4, %xmm4          # 0.85 - beta
    vdivsd    CD1s(%rsp), %xmm4, %xmm4     # /(0.85-0.75)
    vmaxsd    .Lczero(%rip), %xmm4, %xmm4
    vminsd    .Lcone(%rip), %xmm4, %xmm4   # g
    vmovsd    \jo+64(%r12), %xmm5          # u[j+1]
    vmovsd    \jo-48(%r12), %xmm6          # u[j-1]
    vcomisd   %xmm5, %xmm6                 # u[j-1] vs u[j+1]
    ja        .Lzbr\@
    vmovsd    .Lcone(%rip), %xmm4          # else: g = 1
    jmp       .Laft\@
.Lzbr\@:
    vmovsd    .Lc075(%rip), %xmm5
    vsubsd    %xmm3, %xmm5, %xmm5          # 0.75 - z
    vdivsd    .Lchalf(%rip), %xmm5, %xmm5  # /(0.75-0.25)
    vmaxsd    .Lczero(%rip), %xmm5, %xmm5
    vminsd    .Lcone(%rip), %xmm5, %xmm5
    vmaxsd    %xmm5, %xmm4, %xmm4          # g = max(g, g2)
.Laft\@:
    vminsd    %xmm4, %xmm14, %xmm14        # m = min(m, g)
.endm

# WENO face-state reconstruction for cell c (flat in %xmm14)
# s0..s4 = variable k of cells c-2..c+2, which are 56 bytes apart in q.
# fills RCURO (right[c]) and LEFTO (left[c])
.macro WENOBLOCK
    lea     -112(%r12), %rax               # start of variable-0 stencil: cell c-2
    lea     RCURO(%rsp), %rdi
    lea     LEFTO(%rsp), %rsi
    mov     $7, %ecx
.Lwk\@:
    vmovsd  (%rax), %xmm0                  # s0 = var k of cell c-2
    vmovsd  56(%rax), %xmm1                # s1 = var k of cell c-1
    vmovsd  112(%rax), %xmm2               # s2 = var k of cell c
    vmovsd  168(%rax), %xmm3               # s3 = var k of cell c+1
    vmovsd  224(%rax), %xmm4               # s4 = var k of cell c+2
    # ---- b1 ----
    vaddsd  %xmm1, %xmm1, %xmm5            # 2*s1
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5            # t1^2
    vaddsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm6, %xmm6            # 4*s1
    vsubsd  %xmm6, %xmm0, %xmm6            # s0-4*s1
    vaddsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7            # 3*s2
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6            # t2^2
    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lc025(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5            # b1
    # ---- b2 ----
    vaddsd  %xmm2, %xmm2, %xmm7            # 2*s2
    vsubsd  %xmm7, %xmm1, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7            # t3^2
    vsubsd  %xmm3, %xmm1, %xmm8            # s1-s3
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .Lc1312(%rip), %xmm7, %xmm7
    vmulsd  .Lc025(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm6            # b2
    # ---- b3 ----
    vaddsd  %xmm3, %xmm3, %xmm7            # 2*s3
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7            # t5^2
    vaddsd  %xmm2, %xmm2, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8            # 3*s2
    vaddsd  %xmm3, %xmm3, %xmm9
    vaddsd  %xmm9, %xmm9, %xmm9            # 4*s3
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8            # t6^2
    vmulsd  .Lc1312(%rip), %xmm7, %xmm7
    vmulsd  .Lc025(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7            # b3
    # ---- tau, c1..c3 ----
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .Lcabs(%rip), %xmm8, %xmm8     # tau = |b1-b3|
    vaddsd  .Lceps36(%rip), %xmm5, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  .Lcone(%rip), %xmm9, %xmm10    # c1
    vaddsd  .Lceps36(%rip), %xmm6, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  .Lcone(%rip), %xmm9, %xmm11    # c2
    vaddsd  .Lceps36(%rip), %xmm7, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  .Lcone(%rip), %xmm9, %xmm12    # c3
    # ---- right weights (0.1, 0.6, 0.3) ----
    vmulsd  .Lcw1(%rip), %xmm10, %xmm5
    vmulsd  .Lcw2(%rip), %xmm11, %xmm6
    vmulsd  .Lcw3(%rip), %xmm12, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5            # w1
    vdivsd  %xmm8, %xmm6, %xmm6            # w2
    vdivsd  %xmm8, %xmm7, %xmm7            # w3
    # ---- r ----
    vaddsd  %xmm0, %xmm0, %xmm9            # 2*s0
    vmulsd  .Lcd7(%rip), %xmm1, %xmm13     # 7*s1
    vsubsd  %xmm13, %xmm9, %xmm9
    vmulsd  .Lcd11(%rip), %xmm2, %xmm13    # 11*s2
    vaddsd  %xmm13, %xmm9, %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9            # w1*e1
    vmulsd  .Lcd5(%rip), %xmm2, %xmm13     # 5*s2
    vsubsd  %xmm1, %xmm13, %xmm13          # -s1
    vaddsd  %xmm3, %xmm3, %xmm8            # 2*s3
    vaddsd  %xmm8, %xmm13, %xmm13
    vmulsd  %xmm6, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm9, %xmm9
    vaddsd  %xmm2, %xmm2, %xmm13           # 2*s2
    vmulsd  .Lcd5(%rip), %xmm3, %xmm8      # 5*s3
    vaddsd  %xmm8, %xmm13, %xmm13
    vsubsd  %xmm4, %xmm13, %xmm13          # -s4
    vmulsd  %xmm7, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm9, %xmm9
    vdivsd  .Lcd6(%rip), %xmm9, %xmm15     # r
    # ---- left weights (0.3, 0.6, 0.1) ----
    vmulsd  .Lcw3(%rip), %xmm10, %xmm5
    vmulsd  .Lcw2(%rip), %xmm11, %xmm6
    vmulsd  .Lcw1(%rip), %xmm12, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5
    vdivsd  %xmm8, %xmm6, %xmm6
    vdivsd  %xmm8, %xmm7, %xmm7
    # ---- l ----
    vmulsd  .Lcd5(%rip), %xmm1, %xmm13     # 5*s1
    vsubsd  %xmm0, %xmm13, %xmm13          # 5*s1 - s0
    vaddsd  %xmm2, %xmm2, %xmm8            # 2*s2
    vaddsd  %xmm8, %xmm13, %xmm13          # -s0 + 5*s1 + 2*s2
    vmulsd  %xmm5, %xmm13, %xmm9
    vaddsd  %xmm1, %xmm1, %xmm13           # 2*s1
    vmulsd  .Lcd5(%rip), %xmm2, %xmm8      # 5*s2
    vaddsd  %xmm8, %xmm13, %xmm13
    vsubsd  %xmm3, %xmm13, %xmm13          # -s3
    vmulsd  %xmm6, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm9, %xmm9
    vmulsd  .Lcd11(%rip), %xmm2, %xmm13    # 11*s2
    vmulsd  .Lcd7(%rip), %xmm3, %xmm8      # 7*s3
    vsubsd  %xmm8, %xmm13, %xmm13
    vaddsd  %xmm4, %xmm4, %xmm8            # 2*s4
    vaddsd  %xmm8, %xmm13, %xmm13
    vmulsd  %xmm7, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm9, %xmm9
    vdivsd  .Lcd6(%rip), %xmm9, %xmm9      # l
    # ---- flat blending ----
    vmovsd  .Lcone(%rip), %xmm10
    vsubsd  %xmm14, %xmm10, %xmm10         # 1-flat
    vmulsd  %xmm14, %xmm15, %xmm15
    vmulsd  %xmm10, %xmm2, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15         # r
    vmovsd  .Lcone(%rip), %xmm10
    vsubsd  %xmm14, %xmm10, %xmm10
    vmulsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm10, %xmm2, %xmm13
    vaddsd  %xmm13, %xmm9, %xmm9           # l
    # ---- limiter ----
    vsubsd  %xmm2, %xmm15, %xmm10          # r - s2
    vsubsd  %xmm9, %xmm2, %xmm11           # s2 - l
    vmulsd  %xmm11, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
    vcomisd %xmm11, %xmm10
    ja      .Lnli\@
    vmovapd %xmm2, %xmm15                  # r = s2
    vmovapd %xmm2, %xmm9                   # l = s2
.Lnli\@:
    vmovsd  %xmm15, (%rdi)                 # right[c][k] = r
    vmovsd  %xmm9, (%rsi)                  # left[c][k]  = l
    add     $8, %rax
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Lwk\@
.endm

# clamp rho and p in a face-state buffer
.macro CLAMPST o
    vmovsd    \o(%rsp), %xmm0
    vmovsd    SDs(%rsp), %xmm1
    vmaxsd    %xmm1, %xmm0, %xmm0
    vmovsd    %xmm0, \o(%rsp)
    vmovsd    \o+32(%rsp), %xmm0
    vmovsd    SPs(%rsp), %xmm1
    vmaxsd    %xmm1, %xmm0, %xmm0
    vmovsd    %xmm0, \o+32(%rsp)
.endm

# copy RCURO -> RPREVO
.macro CPREV
    vmovsd    RCURO(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO(%rsp)
    vmovsd    RCURO+8(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO+8(%rsp)
    vmovsd    RCURO+16(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO+16(%rsp)
    vmovsd    RCURO+24(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO+24(%rsp)
    vmovsd    RCURO+32(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO+32(%rsp)
    vmovsd    RCURO+40(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO+40(%rsp)
    vmovsd    RCURO+48(%rsp), %xmm0
    vmovsd    %xmm0, RPREVO+48(%rsp)
.endm

# full per-cell state computation (flatten + WENO + clamp)
.macro CELLSTATE
    vmovsd    .Lcone(%rip), %xmm14         # m = 1
    FLATSTEP  -56
    FLATSTEP  0
    FLATSTEP  56
    WENOBLOCK
    CLAMPST   RCURO
    CLAMPST   LEFTO
.endm

# U_K / F_K for a face state (so = state offset, uo/fo = outputs)
.macro UF so, uo, fo
    vmovsd    \so+8(%rsp), %xmm0           # u
    vmovsd    \so+16(%rsp), %xmm1          # v
    vmovsd    \so+24(%rsp), %xmm2          # w
    vmovsd    \so(%rsp), %xmm3             # rho
    vmulsd    %xmm0, %xmm0, %xmm4
    vmulsd    %xmm1, %xmm1, %xmm5
    vaddsd    %xmm5, %xmm4, %xmm4
    vmulsd    %xmm2, %xmm2, %xmm5
    vaddsd    %xmm5, %xmm4, %xmm4          # sp2
    vmulsd    .Lchalf(%rip), %xmm3, %xmm5
    vmulsd    %xmm4, %xmm5, %xmm5          # 0.5*rho*sp2
    vaddsd    \so+48(%rsp), %xmm5, %xmm5   # E (uses re)
    vmovsd    %xmm3, \uo(%rsp)             # U0 = rho
    vmulsd    %xmm3, %xmm0, %xmm6          # rho*u
    vmovsd    %xmm6, \uo+8(%rsp)           # U1
    vmovsd    %xmm6, \fo(%rsp)             # F0 = rho*u
    vmulsd    %xmm6, %xmm0, %xmm7          # rho*u*u
    vaddsd    \so+32(%rsp), %xmm7, %xmm7   # + p
    vmovsd    %xmm7, \fo+8(%rsp)           # F1
    vmulsd    %xmm3, %xmm1, %xmm6          # rho*v
    vmovsd    %xmm6, \uo+16(%rsp)          # U2
    vmulsd    %xmm6, %xmm0, %xmm6          # rho*u*v
    vmovsd    %xmm6, \fo+16(%rsp)          # F2
    vmulsd    %xmm3, %xmm2, %xmm6          # rho*w
    vmovsd    %xmm6, \uo+24(%rsp)          # U3
    vmulsd    %xmm6, %xmm0, %xmm6          # rho*u*w
    vmovsd    %xmm6, \fo+24(%rsp)          # F3
    vaddsd    \so+32(%rsp), %xmm5, %xmm6   # E + p
    vmulsd    %xmm0, %xmm6, %xmm6          # u*(E+p)
    vmovsd    %xmm6, \fo+32(%rsp)          # F4
    vmovsd    %xmm5, \uo+32(%rsp)          # U4 = E
.endm

# copy 5 doubles
.macro COPY5 s, d
    vmovsd    \s(%rsp), %xmm0
    vmovsd    %xmm0, \d(%rsp)
    vmovsd    \s+8(%rsp), %xmm0
    vmovsd    %xmm0, \d+8(%rsp)
    vmovsd    \s+16(%rsp), %xmm0
    vmovsd    %xmm0, \d+16(%rsp)
    vmovsd    \s+24(%rsp), %xmm0
    vmovsd    %xmm0, \d+24(%rsp)
    vmovsd    \s+32(%rsp), %xmm0
    vmovsd    %xmm0, \d+32(%rsp)
.endm

# HLL blend component (uses xmm1=SR, xmm5=SL, xmm3=SR*SL, xmm4=SR-SL)
.macro BLENDC o
    vmovsd    FLO+\o(%rsp), %xmm0
    vmulsd    %xmm1, %xmm0, %xmm0          # SR*F_L
    vmovsd    FRO+\o(%rsp), %xmm2
    vmulsd    %xmm5, %xmm2, %xmm2          # SL*F_R
    vsubsd    %xmm2, %xmm0, %xmm0
    vmovsd    URO+\o(%rsp), %xmm6
    vsubsd    ULO+\o(%rsp), %xmm6, %xmm6   # U_R - U_L
    vmulsd    %xmm3, %xmm6, %xmm6
    vaddsd    %xmm6, %xmm0, %xmm0
    vdivsd    %xmm4, %xmm0, %xmm0
    vmovsd    %xmm0, FB+\o(%rsp)
.endm

# HLLC star-state path (K = L or R):
# so=K state offset, uo=K U buffer, fo=K F buffer
.macro FUS so, uo, fo
    vmovsd    \so(%rsp), %xmm0             # rho_K
    vmovsd    \so+8(%rsp), %xmm1           # u_K
    vmovsd    SVALs(%rsp), %xmm2           # S
    vmovsd    QSs(%rsp), %xmm3             # qs
    vsubsd    %xmm3, %xmm2, %xmm4          # d = S - qs
    vsubsd    %xmm1, %xmm2, %xmm5          # S - u_K
    vdivsd    %xmm4, %xmm5, %xmm5          # (S-u_K)/d
    vmulsd    %xmm0, %xmm5, %xmm6          # base = rho_K*(S-u_K)/d
    # v0
    vsubsd    %xmm0, %xmm6, %xmm7
    vmulsd    %xmm2, %xmm7, %xmm7
    vaddsd    \fo(%rsp), %xmm7, %xmm7
    vmovsd    %xmm7, FB(%rsp)
    # v1
    vmulsd    %xmm3, %xmm6, %xmm7          # Us1 = base*qs
    vmulsd    %xmm0, %xmm1, %xmm8          # U1 = rho*u
    vsubsd    %xmm8, %xmm7, %xmm7
    vmulsd    %xmm2, %xmm7, %xmm7
    vaddsd    \fo+8(%rsp), %xmm7, %xmm7
    vmovsd    %xmm7, FB+8(%rsp)
    # v2
    vmulsd    \so+16(%rsp), %xmm6, %xmm7   # Us2 = base*v
    vmulsd    \so+16(%rsp), %xmm0, %xmm8   # U2 = rho*v
    vsubsd    %xmm8, %xmm7, %xmm7
    vmulsd    %xmm2, %xmm7, %xmm7
    vaddsd    \fo+16(%rsp), %xmm7, %xmm7
    vmovsd    %xmm7, FB+16(%rsp)
    # v3
    vmulsd    \so+24(%rsp), %xmm6, %xmm7   # Us3 = base*w
    vmulsd    \so+24(%rsp), %xmm0, %xmm8   # U3 = rho*w
    vsubsd    %xmm8, %xmm7, %xmm7
    vmulsd    %xmm2, %xmm7, %xmm7
    vaddsd    \fo+24(%rsp), %xmm7, %xmm7
    vmovsd    %xmm7, FB+24(%rsp)
    # v4
    vmulsd    PSs(%rsp), %xmm3, %xmm8      # ps*qs
    vmovsd    \so+32(%rsp), %xmm9          # p_K
    vmulsd    %xmm1, %xmm9, %xmm9          # p_K*u_K
    vsubsd    %xmm9, %xmm8, %xmm8
    vdivsd    %xmm4, %xmm8, %xmm8          # (ps*qs - p*u)/d
    vmulsd    \uo+32(%rsp), %xmm5, %xmm9   # E_K*(S-u_K)/d
    vaddsd    %xmm8, %xmm9, %xmm9          # Us4
    vsubsd    \uo+32(%rsp), %xmm9, %xmm9   # - U4 (E_K)
    vmulsd    %xmm2, %xmm9, %xmm9
    vaddsd    \fo+32(%rsp), %xmm9, %xmm9
    vmovsd    %xmm9, FB+32(%rsp)
.endm

    # ------------------------------------------------------------------
    # void spark_faceflux(long n, const double *q, const long *shock,
    #                     long hybrid, double tiny, double smalldens,
    #                     double smallpres, double cvisc, double *flux)
    #   rdi=n  rsi=q  rdx=shock  rcx=hybrid  xmm0..3=tiny,smalldens,
    #   smallpres,cvisc  r8=flux
    # ------------------------------------------------------------------
spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAMESZ, %rsp

    vmovsd  %xmm0, TINYs(%rsp)
    vmovsd  %xmm1, SDs(%rsp)
    vmovsd  %xmm2, SPs(%rsp)
    vmovsd  %xmm3, CVs(%rsp)
    mov     %rcx, HYBs(%rsp)
    mov     %rcx, %r15                     # hybrid
    # CD1 = 0.85 - 0.75 (exact runtime value)
    vmovsd  .Lc085(%rip), %xmm0
    vsubsd  .Lc075(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, CD1s(%rsp)

    lea     168(%rsi), %r12                # &q[7*(c+4)] for c = -1
    mov     %rdx, %r13                     # shock base (face c -> [r13],[r13+8])
    mov     %r8, %r14                      # flux base (face c -> [r14..r14+32])
    lea     1(%rdi), %rbx                  # main loop count = n+1

    # ---------------- peeled iteration: c = -1 (no face) ----------------
    CELLSTATE
    CPREV                                  # RPREVO = right[-1]
    add     $56, %r12

    # ---------------- main loop: c = 0 .. n ----------------
.Lmain:
    CELLSTATE

    # ---- tiny check ----
    vmovsd  TINYs(%rsp), %xmm2
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  RPREVO(%rsp), %xmm0            # rho_L
    vcomisd %xmm1, %xmm0
    jbe     .Lfk1
    vcomisd %xmm2, %xmm0
    jb      .Lfzero
.Lfk1:
    vmovsd  RPREVO+32(%rsp), %xmm0         # p_L
    vcomisd %xmm1, %xmm0
    jbe     .Lfk2
    vcomisd %xmm2, %xmm0
    jb      .Lfzero
.Lfk2:
    vmovsd  LEFTO(%rsp), %xmm0             # rho_R
    vcomisd %xmm1, %xmm0
    jbe     .Lfk3
    vcomisd %xmm2, %xmm0
    jb      .Lfzero
.Lfk3:
    vmovsd  LEFTO+32(%rsp), %xmm0          # p_R
    vcomisd %xmm1, %xmm0
    jbe     .Lfk4
    vcomisd %xmm2, %xmm0
    jb      .Lfzero
.Lfk4:
    UF      RPREVO, ULO, FLO
    UF      LEFTO, URO, FRO

    # ---- wave speeds ----
    vmovsd  RPREVO+40(%rsp), %xmm0         # gamma_L
    vmulsd  RPREVO+32(%rsp), %xmm0, %xmm0  # *p_L
    vdivsd  RPREVO(%rsp), %xmm0, %xmm0     # /rho_L
    sqrtsd  %xmm0, %xmm0                   # c_L
    vmovsd  LEFTO+40(%rsp), %xmm1          # gamma_R
    vmulsd  LEFTO+32(%rsp), %xmm1, %xmm1
    vdivsd  LEFTO(%rsp), %xmm1, %xmm1
    sqrtsd  %xmm1, %xmm1                   # c_R
    vmovsd  RPREVO+8(%rsp), %xmm2          # u_L
    vmovsd  LEFTO+8(%rsp), %xmm3           # u_R
    vsubsd  %xmm0, %xmm2, %xmm4            # u_L - c_L
    vsubsd  %xmm1, %xmm3, %xmm5            # u_R - c_R
    vminsd  %xmm5, %xmm4, %xmm4            # SL
    vmovsd  %xmm4, SLs(%rsp)
    vaddsd  %xmm0, %xmm2, %xmm4            # u_L + c_L
    vaddsd  %xmm1, %xmm3, %xmm5            # u_R + c_R
    vmaxsd  %xmm5, %xmm4, %xmm4            # SR
    vmovsd  %xmm4, SRs(%rsp)

    # ---- branch selection ----
    test    %r15, %r15
    jz      .Lfyn
    mov     (%r13), %rax                   # shock flag of cell c-1
    or      8(%r13), %rax                  # shock flag of cell c
    jz      .Lfyn

    # ---- hybrid (HLL) path ----
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  SLs(%rsp), %xmm0
    vcomisd %xmm1, %xmm0
    ja      .LfcFL                         # SL > 0 -> F_L
    vmovsd  SRs(%rsp), %xmm0
    vcomisd %xmm1, %xmm0
    jb      .LfcFR                         # SR < 0 -> F_R
    vmovsd  SRs(%rsp), %xmm1               # xmm1 = SR
    vmovsd  SLs(%rsp), %xmm5               # xmm5 = SL
    vmulsd  %xmm5, %xmm1, %xmm3            # SR*SL
    vsubsd  %xmm5, %xmm1, %xmm4            # SR - SL
    BLENDC  0
    BLENDC  8
    BLENDC  16
    BLENDC  24
    BLENDC  32
    jmp     .Lfvisc
.LfcFL:
    COPY5   FLO, FB
    jmp     .Lfvisc
.LfcFR:
    COPY5   FRO, FB
    jmp     .Lfvisc

    # ---- standard path ----
.Lfyn:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  SLs(%rsp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .LfcFL2                        # SL >= 0 -> F_L
    # qs = (aR*u_R - aL*u_L + p_L - p_R)/(aR - aL),  aK = rho_K*(S_K-u_K)
    vmovsd  RPREVO(%rsp), %xmm0            # rho_L
    vmovsd  SLs(%rsp), %xmm1
    vsubsd  RPREVO+8(%rsp), %xmm1, %xmm1   # SL - u_L
    vmulsd  %xmm0, %xmm1, %xmm3            # aL
    vmovsd  LEFTO(%rsp), %xmm0             # rho_R
    vmovsd  SRs(%rsp), %xmm2
    vsubsd  LEFTO+8(%rsp), %xmm2, %xmm2    # SR - u_R
    vmulsd  %xmm0, %xmm2, %xmm4            # aR
    vmulsd  LEFTO+8(%rsp), %xmm4, %xmm5    # aR*u_R
    vmulsd  RPREVO+8(%rsp), %xmm3, %xmm6   # aL*u_L
    vsubsd  %xmm6, %xmm5, %xmm5
    vaddsd  RPREVO+32(%rsp), %xmm5, %xmm5  # + p_L
    vsubsd  LEFTO+32(%rsp), %xmm5, %xmm5   # - p_R
    vsubsd  %xmm3, %xmm4, %xmm6            # aR - aL
    vdivsd  %xmm6, %xmm5, %xmm5            # qs
    vmovsd  %xmm5, QSs(%rsp)
    # ps = aL*(qs - u_L) + p_L
    vsubsd  RPREVO+8(%rsp), %xmm5, %xmm6   # qs - u_L
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  RPREVO+32(%rsp), %xmm6, %xmm6  # ps
    vmovsd  %xmm6, PSs(%rsp)
    # choose K / S
    vxorpd  %xmm7, %xmm7, %xmm7
    vcomisd %xmm7, %xmm5
    jae     .LfuseL                        # qs >= 0 -> K = L, S = SL
    vmovsd  SRs(%rsp), %xmm0
    vcomisd %xmm7, %xmm0
    jae     .LfuseR                        # SR >= 0 -> K = R, S = SR
    COPY5   FRO, FB                        # else F = F_R
    jmp     .Lfvisc
.LfuseL:
    vmovsd  SLs(%rsp), %xmm0
    vmovsd  %xmm0, SVALs(%rsp)
    FUS     RPREVO, ULO, FLO
    jmp     .Lfvisc
.LfuseR:
    vmovsd  SRs(%rsp), %xmm0
    vmovsd  %xmm0, SVALs(%rsp)
    FUS     LEFTO, URO, FRO
    jmp     .Lfvisc
.LfcFL2:
    COPY5   FLO, FB
    jmp     .Lfvisc

.Lfzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, FB(%rsp)
    vmovsd  %xmm0, FB+8(%rsp)
    vmovsd  %xmm0, FB+16(%rsp)
    vmovsd  %xmm0, FB+24(%rsp)
    vmovsd  %xmm0, FB+32(%rsp)

    # ---- artificial viscosity: A = cell c-1, B = cell c ----
.Lfvisc:
    vmovsd  -48(%r12), %xmm0               # u_A
    vmovsd  8(%r12), %xmm1                 # u_B
    vsubsd  %xmm1, %xmm0, %xmm0            # u_A - u_B
    vmaxsd  .Lczero(%rip), %xmm0, %xmm0
    vmulsd  CVs(%rsp), %xmm0, %xmm0        # nu
    # v0: mass
    vmovsd  -56(%r12), %xmm1
    vsubsd  (%r12), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  FB(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14)
    # v1: x-momentum
    vmovsd  -56(%r12), %xmm1
    vmulsd  -48(%r12), %xmm1, %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  8(%r12), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  FB+8(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r14)
    # v2: y-momentum
    vmovsd  -56(%r12), %xmm1
    vmulsd  -40(%r12), %xmm1, %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  16(%r12), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  FB+16(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 16(%r14)
    # v3: z-momentum
    vmovsd  -56(%r12), %xmm1
    vmulsd  -32(%r12), %xmm1, %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  24(%r12), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  FB+24(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 24(%r14)
    # v4: energy
    vmovsd  -48(%r12), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmovsd  -40(%r12), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  -32(%r12), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1            # sp2_A
    vmulsd  .Lchalf(%rip), %xmm1, %xmm1
    vmulsd  -56(%r12), %xmm1, %xmm1
    vaddsd  -8(%r12), %xmm1, %xmm1         # C_A4
    vmovsd  8(%r12), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vmovsd  16(%r12), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  24(%r12), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2            # sp2_B
    vmulsd  .Lchalf(%rip), %xmm2, %xmm2
    vmulsd  (%r12), %xmm2, %xmm2
    vaddsd  48(%r12), %xmm2, %xmm2         # C_B4
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  FB+32(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 32(%r14)

    # ---- advance ----
    CPREV                                  # RPREVO = right[c]
    add     $56, %r12
    add     $8, %r13
    add     $40, %r14
    dec     %rbx
    jnz     .Lmain

    add     $FRAMESZ, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_faceflux, .-spark_faceflux
