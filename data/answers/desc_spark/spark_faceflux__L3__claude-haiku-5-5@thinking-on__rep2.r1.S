/* spark_faceflux: x86-64 GNU as, AT&T syntax, System V ABI
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Register use (callee-saved):
 *   rbx = c (cell index, -1..n)      rbp = hybrid
 *   r12 = n                          r13 = q
 *   r14 = shock                      r15 = flux
 * Stack frame layout (offsets from rsp) documented inline.
 */

/* ---------------------------------------------------------------------------
 * Macros
 * --------------------------------------------------------------------------- */

/* Flattening: one of the three j = c+o contributions, minimum accumulated in xmm15.
 * rdx = address of cell c (variable 0). Uses xmm0-xmm7, xmm15. */
.macro COEFJ o
    movsd 56*(\o+1)+32(%rdx), %xmm0       # p(j+1)
    subsd 56*(\o-1)+32(%rdx), %xmm0       # - p(j-1)
    andpd .LABS(%rip), %xmm0              # d
    movsd 56*(\o+2)+32(%rdx), %xmm1       # p(j+2)
    subsd 56*(\o-2)+32(%rdx), %xmm1       # - p(j-2)
    andpd .LABS(%rip), %xmm1
    maxsd .LK1e99(%rip), %xmm1            # den = max(|...|, 1e-99)
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2                    # beta = d/den
    movsd 56*(\o)+40(%rdx), %xmm3         # gamma_j
    mulsd 56*(\o)+32(%rdx), %xmm3         # gamma_j * p_j
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4                    # z = d/(gamma_j p_j)
    movsd 56*(\o+1)+8(%rdx), %xmm5        # u(j+1)
    ucomisd 56*(\o-1)+8(%rdx), %xmm5      # compare with u(j-1)
    jae 2f                                # u(j+1) >= u(j-1): value = 1
    movsd .LK085(%rip), %xmm6
    subsd %xmm2, %xmm6                    # 0.85 - beta
    divsd 32(%rsp), %xmm6                 # / (0.85 - 0.75)
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    minsd .LK1(%rip), %xmm6               # t1 clamped to [0,1]
    movsd .LK075(%rip), %xmm7
    subsd %xmm4, %xmm7                    # 0.75 - z
    addsd %xmm7, %xmm7                    # / (0.75 - 0.25) = / 0.5
    minsd .LK1(%rip), %xmm7               # t2 capped at 1
    maxsd %xmm7, %xmm6                    # val = max(t1, t2)
    jmp 3f
2:  movsd .LK1(%rip), %xmm6
3:  minsd %xmm6, %xmm15
.endm

/* Zero check: if 0 < x < tiny goto .Lzero_flux */
.macro ZCHK addr
    movsd \addr, %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe 1f
    ucomisd 0(%rsp), %xmm0
    jb .Lzero_flux
1:
.endm

/* Physical flux and conserved vector of a state.
 *   rh, uu, vv, ww, pp, ee : offsets of density, u, v, w, p, E (energy slot)
 *   fb : offset of 5-slot flux output, ub : offset of 5-slot conserved output */
.macro PHYS rh, uu, vv, ww, pp, ee, fb, ub
    movsd \rh(%rsp), %xmm0
    movsd \uu(%rsp), %xmm1
    movsd \vv(%rsp), %xmm2
    movsd \ww(%rsp), %xmm3
    movsd \pp(%rsp), %xmm4
    movsd \ee(%rsp), %xmm5
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6                    # rho u
    movsd %xmm6, \fb(%rsp)                # F0 = rho u
    movsd %xmm6, \ub+8(%rsp)              # U1 = rho u
    movapd %xmm6, %xmm7
    mulsd %xmm1, %xmm7                    # rho u^2
    addsd %xmm4, %xmm7                    # + p
    movsd %xmm7, \fb+8(%rsp)              # F1
    movapd %xmm6, %xmm7
    mulsd %xmm2, %xmm7                    # rho u v
    movsd %xmm7, \fb+16(%rsp)             # F2
    movapd %xmm6, %xmm7
    mulsd %xmm3, %xmm7                    # rho u w
    movsd %xmm7, \fb+24(%rsp)             # F3
    movapd %xmm5, %xmm7
    addsd %xmm4, %xmm7                    # E + p
    mulsd %xmm1, %xmm7                    # (E + p) u
    movsd %xmm7, \fb+32(%rsp)             # F4
    movsd %xmm0, \ub(%rsp)                # U0 = rho
    movapd %xmm0, %xmm7
    mulsd %xmm2, %xmm7                    # rho v
    movsd %xmm7, \ub+16(%rsp)             # U2
    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7                    # rho w
    movsd %xmm7, \ub+24(%rsp)             # U3
    movsd %xmm5, \ub+32(%rsp)             # U4 = E
.endm

/* Star-state flux for the chosen side.
 *   S at 480(%rsp), qs at 464(%rsp), ps at 472(%rsp).
 *   Overwrites the side's physical flux slots with the HLLC flux. */
.macro STAR rh, uu, vv, ww, pp, ee, fb, ub
    movsd 480(%rsp), %xmm8                # S
    movsd 464(%rsp), %xmm9                # qs
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10                   # S - qs
    movsd \uu(%rsp), %xmm11
    movapd %xmm8, %xmm12
    subsd %xmm11, %xmm12                  # S - u
    divsd %xmm10, %xmm12                  # r = (S-u)/(S-qs)
    movsd \rh(%rsp), %xmm13
    movapd %xmm13, %xmm14
    mulsd %xmm12, %xmm14                  # star0 = rho r
    movapd %xmm14, %xmm15
    subsd \ub(%rsp), %xmm15
    mulsd %xmm8, %xmm15
    addsd \fb(%rsp), %xmm15
    movsd %xmm15, \fb(%rsp)
    movapd %xmm14, %xmm15
    mulsd %xmm9, %xmm15                   # star1 = rho r qs
    subsd \ub+8(%rsp), %xmm15
    mulsd %xmm8, %xmm15
    addsd \fb+8(%rsp), %xmm15
    movsd %xmm15, \fb+8(%rsp)
    movsd \vv(%rsp), %xmm15
    mulsd %xmm14, %xmm15                  # star2 = rho v r
    subsd \ub+16(%rsp), %xmm15
    mulsd %xmm8, %xmm15
    addsd \fb+16(%rsp), %xmm15
    movsd %xmm15, \fb+16(%rsp)
    movsd \ww(%rsp), %xmm15
    mulsd %xmm14, %xmm15                  # star3 = rho w r
    subsd \ub+24(%rsp), %xmm15
    mulsd %xmm8, %xmm15
    addsd \fb+24(%rsp), %xmm15
    movsd %xmm15, \fb+24(%rsp)
    movsd \ee(%rsp), %xmm15
    mulsd %xmm12, %xmm15                  # E r
    movsd 472(%rsp), %xmm0                # ps
    mulsd %xmm9, %xmm0                    # ps qs
    movsd \pp(%rsp), %xmm1
    mulsd \uu(%rsp), %xmm1                # p u
    subsd %xmm1, %xmm0                    # ps qs - p u
    divsd %xmm10, %xmm0                   # / (S - qs)
    addsd %xmm0, %xmm15                   # star4
    subsd \ub+32(%rsp), %xmm15
    mulsd %xmm8, %xmm15
    addsd \fb+32(%rsp), %xmm15
    movsd %xmm15, \fb+32(%rsp)
.endm

/* Copy 5 doubles: dst[k] = src[k] */
.macro COPY5 src, dst
    xor %r11d, %r11d
1:  movsd \src(%rsp,%r11,8), %xmm0
    movsd %xmm0, \dst(%rsp,%r11,8)
    inc %r11
    cmp $5, %r11
    jb 1b
.endm

/* Conserved vector of a cell at address in base, written to 5 slots at out. */
.macro CONSV base, out
    movsd 0(\base), %xmm0                 # rho
    movsd 8(\base), %xmm1                 # u
    movsd 16(\base), %xmm2                # v
    movsd 24(\base), %xmm3                # w
    movsd 48(\base), %xmm4                # e
    movsd %xmm0, \out(%rsp)
    movapd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, \out+8(%rsp)
    movapd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, \out+16(%rsp)
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, \out+24(%rsp)
    movapd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5                    # u^2+v^2+w^2
    mulsd %xmm0, %xmm5                    # * rho
    mulsd .LK05(%rip), %xmm5              # * 0.5
    addsd %xmm4, %xmm5                    # + e
    movsd %xmm5, \out+32(%rsp)
.endm

/* ---------------------------------------------------------------------------
 * Function
 * --------------------------------------------------------------------------- */
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $648, %rsp

    /* Frame layout (offsets from rsp):
     *   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 D1=(0.85-0.75), 40 coef
     *   48 cL, 56 cR, 64 SL, 72 SR, 80 EL, 88 ER
     *   96..128 FLXL, 136..168 FLXR, 176..208 UL, 216..248 UR
     *   256..304 Rprev (R of cell c-1), 312..360 Rcur, 368..416 Lcur (L of cell c)
     *   424..456 FLX (face result), 464 qs, 472 ps, 480 S
     *   520..552 CVA, 560..592 CVB, 600 b1, 608 b2, 616 b3, 624 RR, 632 LL, 640 13/12
     */

    mov %rdi, %r12                        # n
    mov %rsi, %r13                        # q
    mov %rdx, %r14                        # shock
    mov %rcx, %rbp                        # hybrid
    mov %r8,  %r15                        # flux

    movsd %xmm0, 0(%rsp)                  # tiny
    movsd %xmm1, 8(%rsp)                  # smalldens
    movsd %xmm2, 16(%rsp)                 # smallpres
    movsd %xmm3, 24(%rsp)                 # cvisc
    movsd .LK085(%rip), %xmm4
    subsd .LK075(%rip), %xmm4
    movsd %xmm4, 32(%rsp)                 # D1 = 0.85 - 0.75
    movsd .LK13(%rip), %xmm4
    divsd .LK12(%rip), %xmm4
    movsd %xmm4, 640(%rsp)                # 13/12

    mov $-1, %rbx                         # c = -1

.Lcell_loop:
    /* ---- Step 1: flattening coefficient of cell c ---- */
    mov %rbx, %rdx
    add $4, %rdx
    imul $56, %rdx, %rdx
    add %r13, %rdx                        # rdx = &cell c
    movsd .LK1(%rip), %xmm15
    COEFJ -1
    COEFJ 0
    COEFJ 1
    movsd %xmm15, 40(%rsp)

    /* ---- Step 2: reconstruction of all 7 variables of cell c ---- */
    mov %rbx, %r10
    add $2, %r10
    imul $56, %r10, %r10
    add %r13, %r10                        # r10 = &cell c-2, variable 0
    xor %r11d, %r11d                      # v = 0
.Lvar_loop:
    movsd 0(%r10), %xmm0                  # s0
    movsd 56(%r10), %xmm1                 # s1
    movsd 112(%r10), %xmm2                # s2
    movsd 168(%r10), %xmm3                # s3
    movsd 224(%r10), %xmm4                # s4

    /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
    movapd %xmm1, %xmm5
    addsd %xmm1, %xmm5                    # 2 s1
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6                    # s0 - 2 s1
    addsd %xmm2, %xmm6                    # a
    mulsd %xmm6, %xmm6
    mulsd 640(%rsp), %xmm6
    movapd %xmm1, %xmm5
    addsd %xmm1, %xmm5                    # 2 s1
    addsd %xmm5, %xmm5                    # 4 s1
    movapd %xmm0, %xmm7
    subsd %xmm5, %xmm7                    # s0 - 4 s1
    movapd %xmm2, %xmm5
    addsd %xmm2, %xmm5                    # 2 s2
    addsd %xmm2, %xmm5                    # 3 s2
    addsd %xmm5, %xmm7                    # b
    mulsd %xmm7, %xmm7
    mulsd .LK025(%rip), %xmm7
    addsd %xmm7, %xmm6                    # b1
    movsd %xmm6, 600(%rsp)

    /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6                    # 2 s2
    subsd %xmm6, %xmm5                    # s1 - 2 s2
    addsd %xmm3, %xmm5                    # p
    mulsd %xmm5, %xmm5
    mulsd 640(%rsp), %xmm5
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6                    # s1 - s3
    mulsd %xmm6, %xmm6
    mulsd .LK025(%rip), %xmm6
    addsd %xmm6, %xmm5                    # b2
    movsd %xmm5, 608(%rsp)

    /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    addsd %xmm3, %xmm6                    # 2 s3
    subsd %xmm6, %xmm5                    # s2 - 2 s3
    addsd %xmm4, %xmm5                    # r
    mulsd %xmm5, %xmm5
    mulsd 640(%rsp), %xmm5
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6                    # 2 s2
    addsd %xmm2, %xmm6                    # 3 s2
    movapd %xmm3, %xmm7
    addsd %xmm3, %xmm7                    # 2 s3
    addsd %xmm7, %xmm7                    # 4 s3
    subsd %xmm7, %xmm6                    # 3 s2 - 4 s3
    addsd %xmm4, %xmm6                    # t
    mulsd %xmm6, %xmm6
    mulsd .LK025(%rip), %xmm6
    addsd %xmm6, %xmm5                    # b3
    movsd %xmm5, 616(%rsp)

    /* tau = |b1 - b3| */
    movsd 600(%rsp), %xmm6
    subsd %xmm5, %xmm6
    andpd .LABS(%rip), %xmm6              # tau

    /* c1, c2, c3 */
    movsd 600(%rsp), %xmm7
    addsd .LK1e36(%rip), %xmm7
    movapd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    addsd .LK1(%rip), %xmm8               # c1
    movsd 608(%rsp), %xmm7
    addsd .LK1e36(%rip), %xmm7
    movapd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    addsd .LK1(%rip), %xmm9               # c2
    movsd 616(%rsp), %xmm7
    addsd .LK1e36(%rip), %xmm7
    movapd %xmm6, %xmm10
    divsd %xmm7, %xmm10
    addsd .LK1(%rip), %xmm10              # c3

    /* left weights -> xmm5,6,7 ; right weights -> xmm8,9,10 */
    movapd %xmm8, %xmm5
    mulsd .LK03(%rip), %xmm5              # wl1 = 0.3 c1
    movapd %xmm9, %xmm6
    mulsd .LK06(%rip), %xmm6              # wl2 = 0.6 c2
    movapd %xmm10, %xmm7
    mulsd .LK01(%rip), %xmm7              # wl3 = 0.1 c3
    mulsd .LK01(%rip), %xmm8              # wr1 = 0.1 c1
    mulsd .LK06(%rip), %xmm9              # wr2 = 0.6 c2
    mulsd .LK03(%rip), %xmm10             # wr3 = 0.3 c3

    /* right-face numerators (over 6) */
    movapd %xmm0, %xmm11
    addsd %xmm0, %xmm11                   # 2 s0
    movapd %xmm1, %xmm12
    mulsd .LK7(%rip), %xmm12              # 7 s1
    subsd %xmm12, %xmm11
    movapd %xmm2, %xmm12
    mulsd .LK11(%rip), %xmm12             # 11 s2
    addsd %xmm12, %xmm11                  # rv1n
    movapd %xmm2, %xmm12
    mulsd .LK5(%rip), %xmm12              # 5 s2
    movapd %xmm3, %xmm13
    addsd %xmm3, %xmm13                   # 2 s3
    addsd %xmm13, %xmm12
    subsd %xmm1, %xmm12                   # rv2n
    movapd %xmm3, %xmm13
    mulsd .LK5(%rip), %xmm13              # 5 s3
    movapd %xmm2, %xmm14
    addsd %xmm2, %xmm14                   # 2 s2
    addsd %xmm13, %xmm14
    subsd %xmm4, %xmm14                   # rv3n
    mulsd %xmm8, %xmm11
    mulsd %xmm9, %xmm12
    mulsd %xmm10, %xmm14
    addsd %xmm12, %xmm11
    addsd %xmm14, %xmm11                  # weighted sum
    addsd %xmm9, %xmm8
    addsd %xmm10, %xmm8                   # Dr
    divsd %xmm8, %xmm11
    divsd .LK6(%rip), %xmm11              # R
    movsd %xmm11, 624(%rsp)

    /* left-face numerators (over 6) */
    movapd %xmm1, %xmm11
    mulsd .LK5(%rip), %xmm11              # 5 s1
    movapd %xmm2, %xmm12
    addsd %xmm2, %xmm12                   # 2 s2
    addsd %xmm12, %xmm11
    subsd %xmm0, %xmm11                   # lv1n
    movapd %xmm1, %xmm12
    addsd %xmm1, %xmm12                   # 2 s1
    movapd %xmm2, %xmm13
    mulsd .LK5(%rip), %xmm13              # 5 s2
    addsd %xmm13, %xmm12
    subsd %xmm3, %xmm12                   # lv2n
    movapd %xmm2, %xmm13
    mulsd .LK11(%rip), %xmm13             # 11 s2
    movapd %xmm3, %xmm14
    mulsd .LK7(%rip), %xmm14              # 7 s3
    subsd %xmm14, %xmm13
    movapd %xmm4, %xmm14
    addsd %xmm4, %xmm14                   # 2 s4
    addsd %xmm14, %xmm13                  # lv3n
    mulsd %xmm5, %xmm11
    mulsd %xmm6, %xmm12
    mulsd %xmm7, %xmm13
    addsd %xmm12, %xmm11
    addsd %xmm13, %xmm11                  # weighted sum
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5                    # Dl
    divsd %xmm5, %xmm11
    divsd .LK6(%rip), %xmm11              # L
    movsd %xmm11, 632(%rsp)

    /* mix with cell value: value = coef*value + (1-coef)*s2 */
    movsd 40(%rsp), %xmm5                 # coef
    movsd 624(%rsp), %xmm11
    subsd %xmm2, %xmm11
    mulsd %xmm5, %xmm11
    addsd %xmm2, %xmm11                   # Rm
    movsd 632(%rsp), %xmm12
    subsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm2, %xmm12                   # Lm

    /* if (Rm - s2)*(s2 - Lm) <= 0 then both = s2 */
    movapd %xmm11, %xmm13
    subsd %xmm2, %xmm13                   # Rm - s2
    movapd %xmm2, %xmm14
    subsd %xmm12, %xmm14                  # s2 - Lm
    mulsd %xmm14, %xmm13
    xorpd %xmm14, %xmm14
    ucomisd %xmm14, %xmm13
    ja .Lkeep1
    movapd %xmm2, %xmm11
    movapd %xmm2, %xmm12
.Lkeep1:
    movsd %xmm11, 312(%rsp,%r11,8)        # Rcur[v]
    movsd %xmm12, 368(%rsp,%r11,8)        # Lcur[v]
    add $8, %r10
    inc %r11
    cmp $7, %r11
    jb .Lvar_loop

    /* Floors: density >= smalldens, pressure >= smallpres (both face states) */
    movsd 8(%rsp), %xmm15
    movsd 312(%rsp), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 368(%rsp), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 16(%rsp), %xmm15
    movsd 344(%rsp), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 344(%rsp)
    movsd 400(%rsp), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 400(%rsp)

    /* ---- Faces: only for c >= 0 (face f = c, between cells c-1 and c) ---- */
    test %rbx, %rbx
    js .Lnoface

    ZCHK 256(%rsp)                        # rhoL
    ZCHK 288(%rsp)                        # pL
    ZCHK 368(%rsp)                        # rhoR
    ZCHK 400(%rsp)                        # pR

    /* cL = sqrt(gL pL / rhoL) */
    movsd 296(%rsp), %xmm0
    mulsd 288(%rsp), %xmm0
    divsd 256(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 48(%rsp)
    /* cR = sqrt(gR pR / rhoR) */
    movsd 408(%rsp), %xmm0
    mulsd 400(%rsp), %xmm0
    divsd 368(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 56(%rsp)

    /* EL = 0.5 rhoL (uL^2+vL^2+wL^2) + eL */
    movsd 264(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 272(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 256(%rsp), %xmm0
    mulsd .LK05(%rip), %xmm0
    addsd 304(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)
    /* ER = 0.5 rhoR (uR^2+vR^2+wR^2) + eR */
    movsd 376(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 384(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 392(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 368(%rsp), %xmm0
    mulsd .LK05(%rip), %xmm0
    addsd 416(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd 264(%rsp), %xmm0
    subsd 48(%rsp), %xmm0
    movsd 376(%rsp), %xmm1
    subsd 56(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)
    /* SR = max(uL+cL, uR+cR) */
    movsd 264(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd 376(%rsp), %xmm1
    addsd 56(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)

    /* Physical fluxes and conserved vectors of both sides */
    PHYS 256, 264, 272, 280, 288, 80, 96, 176
    PHYS 368, 376, 384, 392, 400, 88, 136, 216

    /* ---- Riemann solver ---- */
    test %rbp, %rbp
    jz .Lnohyb
    mov (%r14,%rbx,8), %rax               # shock of cell c-1
    mov 8(%r14,%rbx,8), %rdx              # shock of cell c
    or %rdx, %rax
    jz .Lnohyb

    /* hybrid branch */
    movsd 64(%rsp), %xmm0                 # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Lh_nSL
    COPY5 96, 424                         # FL
    jmp .Lvisc
.Lh_nSL:
    movsd 72(%rsp), %xmm0                 # SR
    ucomisd %xmm1, %xmm0
    jae .Lh_hll
    COPY5 136, 424                        # FR
    jmp .Lvisc
.Lh_hll:
    movsd 72(%rsp), %xmm8                 # SR
    movsd 64(%rsp), %xmm9                 # SL
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10                   # SR - SL
    movapd %xmm8, %xmm11
    mulsd %xmm9, %xmm11                   # SR SL
    xor %r11d, %r11d
.Lhll_loop:
    movsd 96(%rsp,%r11,8), %xmm0          # FL_k
    mulsd %xmm8, %xmm0                    # SR FL_k
    movsd 136(%rsp,%r11,8), %xmm1         # FR_k
    mulsd %xmm9, %xmm1                    # SL FR_k
    subsd %xmm1, %xmm0
    movsd 216(%rsp,%r11,8), %xmm2         # UR_k
    subsd 176(%rsp,%r11,8), %xmm2         # UR_k - UL_k
    mulsd %xmm11, %xmm2                   # SR SL (UR-UL)
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0                   # / (SR - SL)
    movsd %xmm0, 424(%rsp,%r11,8)
    inc %r11
    cmp $5, %r11
    jb .Lhll_loop
    jmp .Lvisc

.Lnohyb:
    movsd 64(%rsp), %xmm0                 # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lnh_wave
    COPY5 96, 424                         # SL >= 0: left physical flux
    jmp .Lvisc

.Lnh_wave:
    movsd 72(%rsp), %xmm8                 # SR
    movsd 64(%rsp), %xmm9                 # SL
    movsd 376(%rsp), %xmm10               # uR
    movsd 264(%rsp), %xmm11               # uL
    movsd 368(%rsp), %xmm12               # rhoR
    movsd 256(%rsp), %xmm13               # rhoL
    movapd %xmm8, %xmm0
    subsd %xmm10, %xmm0                   # aR = SR - uR
    movapd %xmm9, %xmm1
    subsd %xmm11, %xmm1                   # aL = SL - uL
    movapd %xmm12, %xmm2
    mulsd %xmm10, %xmm2                   # rhoR uR
    mulsd %xmm0, %xmm2                    # rhoR uR aR
    movapd %xmm13, %xmm3
    mulsd %xmm11, %xmm3                   # rhoL uL
    mulsd %xmm1, %xmm3                    # rhoL uL aL
    subsd %xmm3, %xmm2
    addsd 288(%rsp), %xmm2                # + pL
    subsd 400(%rsp), %xmm2                # - pR   (numerator)
    movapd %xmm12, %xmm3
    mulsd %xmm0, %xmm3                    # rhoR aR
    movapd %xmm13, %xmm4
    mulsd %xmm1, %xmm4                    # rhoL aL
    subsd %xmm4, %xmm3                    # denominator
    divsd %xmm3, %xmm2                    # qs
    movsd %xmm2, 464(%rsp)
    movapd %xmm2, %xmm4
    subsd %xmm11, %xmm4                   # qs - uL
    mulsd %xmm1, %xmm4                    # * aL
    mulsd %xmm13, %xmm4                   # * rhoL
    addsd 288(%rsp), %xmm4                # + pL
    movsd %xmm4, 472(%rsp)                # ps
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm2                  # qs vs 0
    jb .Lnh_rchk
    /* qs >= 0: left side with S = SL */
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 480(%rsp)
    STAR 256, 264, 272, 280, 288, 80, 96, 176
    COPY5 96, 424
    jmp .Lvisc

.Lnh_rchk:
    movsd 72(%rsp), %xmm0                 # SR
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lnh_fr
    /* qs < 0 and SR >= 0: right side with S = SR */
    movsd %xmm0, 480(%rsp)
    STAR 368, 376, 384, 392, 400, 88, 136, 216
    COPY5 136, 424
    jmp .Lvisc

.Lnh_fr:
    COPY5 136, 424                        # SR < 0: right physical flux
    jmp .Lvisc

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 424(%rsp)
    movsd %xmm0, 432(%rsp)
    movsd %xmm0, 440(%rsp)
    movsd %xmm0, 448(%rsp)
    movsd %xmm0, 456(%rsp)

/* ---- Viscosity (applied to every face) and store ---- */
.Lvisc:
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r13, %rax                        # &cell c-1 (A)
    mov %rbx, %rdx
    add $4, %rdx
    imul $56, %rdx, %rdx
    add %r13, %rdx                        # &cell c   (B)
    CONSV %rax, 520                       # CVA
    CONSV %rdx, 560                       # CVB
    movsd 8(%rax), %xmm0                  # uA
    subsd 8(%rdx), %xmm0                  # uA - uB
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd 24(%rsp), %xmm0                 # nu = cvisc * max(uA-uB, 0)
    xor %r11d, %r11d
.Lvadd:
    movsd 520(%rsp,%r11,8), %xmm1
    subsd 560(%rsp,%r11,8), %xmm1         # CVA - CVB
    mulsd %xmm0, %xmm1
    addsd 424(%rsp,%r11,8), %xmm1
    movsd %xmm1, 424(%rsp,%r11,8)
    inc %r11
    cmp $5, %r11
    jb .Lvadd

    imul $40, %rbx, %rcx
    add %r15, %rcx                        # &flux[5c]
    xor %r11d, %r11d
.Lstore:
    movsd 424(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    inc %r11
    cmp $5, %r11
    jb .Lstore

/* ---- Advance: Rprev <- Rcur, next cell ---- */
.Lnoface:
    xor %r11d, %r11d
.Lcp:
    movsd 312(%rsp,%r11,8), %xmm0
    movsd %xmm0, 256(%rsp,%r11,8)
    inc %r11
    cmp $7, %r11
    jb .Lcp

    inc %rbx
    cmp %r12, %rbx
    jle .Lcell_loop

    add $648, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

/* ---------------------------------------------------------------------------
 * Constants
 * --------------------------------------------------------------------------- */
    .section .rodata
    .p2align 4
.LABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LK1:    .double 1.0
.LK05:   .double 0.5
.LK025:  .double 0.25
.LK13:   .double 13.0
.LK12:   .double 12.0
.LK1e36: .double 1e-36
.LK1e99: .double 1e-99
.LK01:   .double 0.1
.LK03:   .double 0.3
.LK06:   .double 0.6
.LK5:    .double 5.0
.LK7:    .double 7.0
.LK11:   .double 11.0
.LK6:    .double 6.0
.LK085:  .double 0.85
.LK075:  .double 0.75

    .section .note.GNU-stack,"",@progbits
