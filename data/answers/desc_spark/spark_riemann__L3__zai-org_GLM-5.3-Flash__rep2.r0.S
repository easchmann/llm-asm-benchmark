# spark_riemann --- HLLC/HLLE Riemann solver
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# System V AMD64, GNU assembler (AT&T syntax). Uses SSE2 only.

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# ---- stack frame offsets (locals) -------------------------------------------

# left state block (also right block shifted by 128)
        .set    lr,  0                  # rho
        .set    lu,  8                  # u
        .set    lv,  16                 # v
        .set    lw,  24                 # w
        .set    lp,  32                 # p
        .set    le,  40                 # total energy E (also conserved[4])
        .set    lcs, 48                 # sound speed
        .set    lu1, 56                 # rho*u
        .set    lu2, 64                 # rho*v
        .set    lu3, 72                 # rho*w
        .set    lf0, 88                 # physical flux components
        .set    lf1, 96
        .set    lf2, 104
        .set    lf3, 112
        .set    lf4, 120

        .set    rr,  128
        .set    ru,  136
        .set    rv,  144
        .set    rw,  152
        .set    rp,  160
        .set    re,  168
        .set    rcs, 176
        .set    ru1, 184
        .set    ru2, 192
        .set    ru3, 200
        .set    rf0, 216
        .set    rf1, 224
        .set    rf2, 232
        .set    rf3, 240
        .set    rf4, 248

        .set    vsl, 256                # SL
        .set    vsr, 264                # SR
        .set    vqs, 272                # contact speed
        .set    vps, 280                # contact pressure
        .set    vden, 288               # SR - SL (HLLE denominator)
        .set    vtiny, 304

# ---- macro: load one side state, compute cs, E, conserved U, flux F ----------
# side block base in %r10, source data at (\src)
        .macro  SIDE src
        movsd   (\src), %xmm1           # rho
        movsd   8(\src), %xmm2          # u
        movsd   16(\src), %xmm3         # v
        movsd   24(\src), %xmm4         # w
        movsd   32(\src), %xmm5         # p
        movsd   40(\src), %xmm6         # gamma
        movsd   48(\src), %xmm7         # e (internal energy per volume)
        movsd   %xmm1, lr(%r10)
        movsd   %xmm2, lu(%r10)
        movsd   %xmm3, lv(%r10)
        movsd   %xmm4, lw(%r10)
        movsd   %xmm5, lp(%r10)
        # sound speed cs = sqrt(gamma*p/rho)
        movapd  %xmm6, %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm1, %xmm8
        sqrtsd  %xmm8, %xmm8
        movsd   %xmm8, lcs(%r10)
        # E = 0.5*rho*(u^2+v^2+w^2) + e
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9            # u^2
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8            # v^2
        addsd   %xmm8, %xmm9
        movapd  %xmm4, %xmm8
        mulsd   %xmm4, %xmm8            # w^2
        addsd   %xmm8, %xmm9
        mulsd   %xmm1, %xmm9            # *rho
        mulsd   halfc(%rip), %xmm9      # *0.5
        addsd   %xmm7, %xmm9
        movsd   %xmm9, le(%r10)
        # U1 = rho*u ; F0 = rho*u
        movapd  %xmm1, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, lu1(%r10)
        movsd   %xmm8, lf0(%r10)
        # U2 = rho*v ; F2 = rho*v*u
        movapd  %xmm1, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, lu2(%r10)
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, lf2(%r10)
        # U3 = rho*w ; F3 = rho*w*u
        movapd  %xmm1, %xmm8
        mulsd   %xmm4, %xmm8
        movsd   %xmm8, lu3(%r10)
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, lf3(%r10)
        # F1 = rho*u^2 + p
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm9, lf1(%r10)
        # F4 = (E+p)*u
        movsd   le(%r10), %xmm8
        addsd   %xmm5, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, lf4(%r10)
        .endm

# ---- macro: one HLLE combined-flux component --------------------------------
# xmm1 = SR, xmm2 = SL, xmm3 = SR*SL, vden(%rsp) = SR-SL
        .macro  HCOMP ul_l, ul_r, f_l, f_r, so
        movsd   \ul_r(%rsp), %xmm4      # UR
        subsd   \ul_l(%rsp), %xmm4      # UR - UL
        mulsd   %xmm3, %xmm4            # SR*SL*(UR-UL)
        movsd   \f_r(%rsp), %xmm5
        mulsd   %xmm2, %xmm5            # SL*FR
        movsd   \f_l(%rsp), %xmm6
        mulsd   %xmm1, %xmm6            # SR*FL
        subsd   %xmm5, %xmm6            # SR*FL - SL*FR
        addsd   %xmm4, %xmm6
        divsd   vden(%rsp), %xmm6
        movsd   %xmm6, \so(%r9)
        .endm

# ---- macro: HLLC star-region flux for side block at %r10, S in %xmm1 ---------
        .macro  STARALL
        movsd   lu(%r10), %xmm2         # u (side)
        movsd   %xmm1, %xmm3
        subsd   %xmm2, %xmm3            # S - u
        movsd   vqs(%rsp), %xmm4        # qs
        movsd   %xmm1, %xmm5
        subsd   %xmm4, %xmm5            # S - qs
        divsd   %xmm5, %xmm3            # r = (S-u)/(S-qs)
        movsd   lr(%r10), %xmm6         # rho
        mulsd   %xmm3, %xmm6            # rho*r
        # component 0: F + S*(rho*r - rho)
        subsd   lr(%r10), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   lf0(%r10), %xmm6
        movsd   %xmm6, (%r9)
        # component 1: F + S*(rho*r*qs - rho*u)
        movsd   lu1(%r10), %xmm7
        movsd   lr(%r10), %xmm8
        mulsd   %xmm3, %xmm8
        mulsd   %xmm4, %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   lf1(%r10), %xmm8
        movsd   %xmm8, 8(%r9)
        # component 2: F + S*(rho*v*r - rho*v)
        movsd   lu2(%r10), %xmm7
        movapd  %xmm7, %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   lf2(%r10), %xmm8
        movsd   %xmm8, 16(%r9)
        # component 3: F + S*(rho*w*r - rho*w)
        movsd   lu3(%r10), %xmm7
        movapd  %xmm7, %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   lf3(%r10), %xmm8
        movsd   %xmm8, 24(%r9)
        # component 4: Ustar4 = E*r + (ps*qs - p*u)/(S-qs); flux = F + S*(Ustar4 - E)
        movsd   le(%r10), %xmm7
        movapd  %xmm7, %xmm8
        mulsd   %xmm3, %xmm8            # E*r
        movsd   vps(%rsp), %xmm9
        mulsd   %xmm4, %xmm9            # ps*qs
        movsd   lp(%r10), %xmm10
        mulsd   lu(%r10), %xmm10        # p*u
        subsd   %xmm10, %xmm9           # ps*qs - p*u
        divsd   %xmm5, %xmm9            # /(S-qs)
        addsd   %xmm9, %xmm8            # Ustar4
        subsd   %xmm7, %xmm8            # Ustar4 - E
        mulsd   %xmm1, %xmm8
        addsd   lf4(%r10), %xmm8
        movsd   %xmm8, 32(%r9)
        .endm

# ---- function ---------------------------------------------------------------
spark_riemann:
        sub     $320, %rsp
        movsd   %xmm0, vtiny(%rsp)      # save tiny (xmm0 now scratch)
        add     $56, %rsi               # qm pointer -> left-face state of cell 0
        add     $8, %rcx                # shock pointer -> shock[1] (cell 0)
        add     $1, %rdi                # face counter = n+1

.Lloop:
        # ---- degenerate-state check: zero flux if any rho or p < tiny ----
        movsd   vtiny(%rsp), %xmm0
        movsd   (%rdx), %xmm1           # rhoL
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   32(%rdx), %xmm1         # pL
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   (%rsi), %xmm1           # rhoR
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   32(%rsi), %xmm1         # pR
        ucomisd %xmm0, %xmm1
        jb      .Lzero

        # ---- build both sides ----
        mov     %rsp, %r10              # left side block base
        SIDE    %rdx                    # left state from qp (right face of cell f-1)
        lea     128(%rsp), %r10         # right side block base
        SIDE    %rsi                    # right state from qm (left face of cell f)

        # ---- Davis wave-speed estimates ----
        movsd   lu(%rsp), %xmm1
        subsd   lcs(%rsp), %xmm1        # uL - csL
        movsd   ru(%rsp), %xmm2
        subsd   rcs(%rsp), %xmm2        # uR - csR
        minsd   %xmm2, %xmm1
        movsd   %xmm1, vsl(%rsp)        # SL
        movsd   lu(%rsp), %xmm1
        addsd   lcs(%rsp), %xmm1        # uL + csL
        movsd   ru(%rsp), %xmm2
        addsd   rcs(%rsp), %xmm2        # uR + csR
        maxsd   %xmm2, %xmm1
        movsd   %xmm1, vsr(%rsp)        # SR

        # ---- hybrid mode with shock flags ? ----
        testq   $1, %r8
        jz      .Lhllc
        mov     -8(%rcx), %rax          # shock[f]   (cell f-1)
        orq     (%rcx), %rax            # shock[f+1] (cell f)
        jz      .Lhllc

        # ================= HLLE flux =================
        pxor    %xmm0, %xmm0
        movsd   vsl(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        ja      .Lout_left              # SL > 0 -> left flux
        movsd   vsr(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jb      .Lout_right             # SR < 0 -> right flux
        # combined HLLE flux
        movsd   vsr(%rsp), %xmm1
        movsd   vsl(%rsp), %xmm2
        movapd  %xmm1, %xmm3
        mulsd   %xmm2, %xmm3            # SR*SL
        movapd  %xmm1, %xmm4
        subsd   %xmm2, %xmm4            # SR - SL
        movsd   %xmm4, vden(%rsp)
        HCOMP   lr, rr, lf0, rf0, 0     # mass
        HCOMP   lu1, ru1, lf1, rf1, 8   # x-momentum
        HCOMP   lu2, ru2, lf2, rf2, 16  # y-momentum
        HCOMP   lu3, ru3, lf3, rf3, 24  # z-momentum
        HCOMP   le, re, lf4, rf4, 32    # energy
        jmp     .Lnext

        # ================= HLLC flux =================
.Lhllc:
        pxor    %xmm0, %xmm0
        movsd   vsl(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jae     .Lout_left              # SL >= 0 -> left flux

        # A = rhoR*(SR-uR),  B = rhoL*(SL-uL)
        movsd   vsr(%rsp), %xmm3        # SR
        movsd   ru(%rsp), %xmm2         # uR
        movsd   rr(%rsp), %xmm4         # rhoR
        movsd   %xmm3, %xmm5
        subsd   %xmm2, %xmm5            # SR - uR
        mulsd   %xmm4, %xmm5            # A
        movsd   vsl(%rsp), %xmm6        # SL
        movsd   lu(%rsp), %xmm7         # uL
        movsd   lr(%rsp), %xmm8         # rhoL
        movsd   %xmm6, %xmm9
        subsd   %xmm7, %xmm9            # SL - uL
        mulsd   %xmm8, %xmm9            # B
        # denom = A - B
        movapd  %xmm5, %xmm10
        subsd   %xmm9, %xmm10
        # numerator = A*uR - B*uL + pL - pR
        movapd  %xmm5, %xmm11
        mulsd   %xmm2, %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm7, %xmm12
        subsd   %xmm12, %xmm11
        movsd   lp(%rsp), %xmm13        # pL
        addsd   %xmm13, %xmm11
        movsd   rp(%rsp), %xmm5         # pR
        subsd   %xmm5, %xmm11
        # qs
        divsd   %xmm10, %xmm11
        movsd   %xmm11, vqs(%rsp)
        # ps = B*(qs - uL) + pL
        movapd  %xmm11, %xmm12
        subsd   %xmm7, %xmm12           # qs - uL
        mulsd   %xmm9, %xmm12
        addsd   %xmm13, %xmm12
        movsd   %xmm12, vps(%rsp)

        pxor    %xmm0, %xmm0
        comisd  %xmm0, %xmm11           # qs >= 0 ?
        jae     .Lstar_left
        movsd   vsr(%rsp), %xmm1
        comisd  %xmm0, %xmm1            # SR >= 0 ?
        jae     .Lstar_right
        jmp     .Lout_right             # SR < 0 -> right flux

.Lstar_left:
        mov     %rsp, %r10              # left side block
        movsd   vsl(%rsp), %xmm1        # S = SL
        STARALL
        jmp     .Lnext
.Lstar_right:
        lea     128(%rsp), %r10         # right side block
        movsd   vsr(%rsp), %xmm1        # S = SR
        STARALL
        jmp     .Lnext

        # ================= straight flux outputs =================
.Lout_left:
        movsd   lf0(%rsp), %xmm1
        movsd   %xmm1, (%r9)
        movsd   lf1(%rsp), %xmm1
        movsd   %xmm1, 8(%r9)
        movsd   lf2(%rsp), %xmm1
        movsd   %xmm1, 16(%r9)
        movsd   lf3(%rsp), %xmm1
        movsd   %xmm1, 24(%r9)
        movsd   lf4(%rsp), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext
.Lout_right:
        movsd   rf0(%rsp), %xmm1
        movsd   %xmm1, (%r9)
        movsd   rf1(%rsp), %xmm1
        movsd   %xmm1, 8(%r9)
        movsd   rf2(%rsp), %xmm1
        movsd   %xmm1, 16(%r9)
        movsd   rf3(%rsp), %xmm1
        movsd   %xmm1, 24(%r9)
        movsd   rf4(%rsp), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        # ================= zero flux =================
.Lzero:
        pxor    %xmm0, %xmm0
        movups  %xmm0, (%r9)
        movups  %xmm0, 16(%r9)
        movsd   %xmm0, 32(%r9)

        # ================= advance to next face =================
.Lnext:
        add     $56, %rdx               # next qp state
        add     $56, %rsi               # next qm state
        add     $8, %rcx                # next shock flags
        add     $40, %r9                # next flux block
        dec     %rdi
        jnz     .Lloop

        add     $320, %rsp
        ret

        .section .rodata
        .align 16
halfc:  .double 0.5
