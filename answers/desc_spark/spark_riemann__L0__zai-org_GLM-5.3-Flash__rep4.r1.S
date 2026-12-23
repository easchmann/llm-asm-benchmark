/* spark_riemann — approximate Riemann flux evaluation (GNU as, AT&T syntax) */
    .text
    .p2align 4
    .globl spark_riemann
    .type  spark_riemann, @function
spark_riemann:
    push   %rbx
    lea    1(%rdi), %r10           # loop count = n + 1 faces
    add    $56, %rsi               # %rsi = left state of cell 0 = qm + 7 doubles
    sub    $176, %rsp              # UL@0 FL@40 UR@80 FR@120 tiny@160 pad@168
    movsd  %xmm0, 160(%rsp)        # save tiny: %xmm0 is clobbered inside loop
.Lloop:
    /* ---- load face states ---- */
    movsd  (%rdx), %xmm1           # rL
    movsd  8(%rdx), %xmm2          # uL
    movsd  32(%rdx), %xmm3         # pL
    movsd  (%rsi), %xmm4           # rR
    movsd  8(%rsi), %xmm5          # uR
    movsd  32(%rsi), %xmm6         # pR

    /* ---- degenerate check: 0 < x < tiny for rL,rR,pL,pR => zero flux ---- */
    pxor   %xmm7, %xmm7
    comisd 160(%rsp), %xmm1        # rL vs tiny
    jae    .Lck1
    comisd %xmm7, %xmm1            # rL > 0 ?
    ja     .Lzero
.Lck1:
    comisd 160(%rsp), %xmm4        # rR vs tiny
    jae    .Lck2
    comisd %xmm7, %xmm4
    ja     .Lzero
.Lck2:
    comisd 160(%rsp), %xmm3        # pL vs tiny
    jae    .Lck3
    comisd %xmm7, %xmm3
    ja     .Lzero
.Lck3:
    comisd 160(%rsp), %xmm6        # pR vs tiny
    jae    .Lck4
    comisd %xmm7, %xmm6
    ja     .Lzero
.Lck4:

    /* ---- sound speeds ---- */
    movsd  40(%rdx), %xmm8         # gamcL
    mulsd  %xmm3, %xmm8            # gamcL*pL
    divsd  %xmm1, %xmm8            # /rL
    sqrtsd %xmm8, %xmm8            # cL
    movsd  40(%rsi), %xmm9         # gamcR
    mulsd  %xmm6, %xmm9
    divsd  %xmm4, %xmm9
    sqrtsd %xmm9, %xmm9            # cR

    /* ---- SL, SR ---- */
    movapd %xmm2, %xmm10
    subsd  %xmm8, %xmm10           # uL - cL
    movapd %xmm5, %xmm12
    subsd  %xmm9, %xmm12           # uR - cR
    minsd  %xmm12, %xmm10          # SL
    movapd %xmm2, %xmm11
    addsd  %xmm8, %xmm11           # uL + cL
    movapd %xmm5, %xmm12
    addsd  %xmm9, %xmm12           # uR + cR
    maxsd  %xmm12, %xmm11          # SR

    /* ---- left conserved state / flux ---- */
    movsd  16(%rdx), %xmm12        # vyL
    movsd  24(%rdx), %xmm13        # vzL
    movsd  %xmm1, (%rsp)           # UL0 = rL
    movapd %xmm1, %xmm14
    mulsd  %xmm2, %xmm14           # FL0 = rL*uL
    movsd  %xmm14, 8(%rsp)         # UL1
    movsd  %xmm14, 40(%rsp)        # FL0
    mulsd  %xmm2, %xmm14
    addsd  %xmm3, %xmm14
    movsd  %xmm14, 48(%rsp)        # FL1
    movapd %xmm12, %xmm14
    mulsd  %xmm1, %xmm14           # rL*vyL
    movsd  %xmm14, 16(%rsp)        # UL2
    movsd  40(%rsp), %xmm14
    mulsd  %xmm12, %xmm14          # FL0*vyL
    movsd  %xmm14, 56(%rsp)        # FL2
    movapd %xmm13, %xmm14
    mulsd  %xmm1, %xmm14           # rL*vzL
    movsd  %xmm14, 24(%rsp)        # UL3
    movsd  40(%rsp), %xmm14
    mulsd  %xmm13, %xmm14          # FL0*vzL
    movsd  %xmm14, 64(%rsp)        # FL3
    movapd %xmm2, %xmm15
    mulsd  %xmm2, %xmm15           # uL^2
    movapd %xmm12, %xmm14
    mulsd  %xmm12, %xmm14          # vyL^2
    addsd  %xmm14, %xmm15
    movapd %xmm13, %xmm14
    mulsd  %xmm13, %xmm14          # vzL^2
    addsd  %xmm14, %xmm15          # u2L
    movapd %xmm1, %xmm14
    mulsd  .LC05(%rip), %xmm14     # 0.5*rL
    mulsd  %xmm15, %xmm14          # *u2L
    addsd  48(%rdx), %xmm14        # + rhoeL
    movsd  %xmm14, 32(%rsp)        # UL4
    addsd  %xmm3, %xmm14
    mulsd  %xmm2, %xmm14
    movsd  %xmm14, 72(%rsp)        # FL4

    /* ---- right conserved state / flux ---- */
    movsd  16(%rsi), %xmm12        # vyR
    movsd  24(%rsi), %xmm13        # vzR
    movsd  %xmm4, 80(%rsp)         # UR0 = rR
    movapd %xmm4, %xmm14
    mulsd  %xmm5, %xmm14           # FR0 = rR*uR
    movsd  %xmm14, 88(%rsp)        # UR1
    movsd  %xmm14, 120(%rsp)       # FR0
    mulsd  %xmm5, %xmm14
    addsd  %xmm6, %xmm14
    movsd  %xmm14, 128(%rsp)       # FR1
    movapd %xmm12, %xmm14
    mulsd  %xmm4, %xmm14           # rR*vyR
    movsd  %xmm14, 96(%rsp)        # UR2
    movsd  120(%rsp), %xmm14
    mulsd  %xmm12, %xmm14          # FR0*vyR
    movsd  %xmm14, 136(%rsp)       # FR2
    movapd %xmm13, %xmm14
    mulsd  %xmm4, %xmm14           # rR*vzR
    movsd  %xmm14, 104(%rsp)       # UR3
    movsd  120(%rsp), %xmm14
    mulsd  %xmm13, %xmm14          # FR0*vzR
    movsd  %xmm14, 144(%rsp)       # FR3
    movapd %xmm5, %xmm15
    mulsd  %xmm5, %xmm15           # uR^2
    movapd %xmm12, %xmm14
    mulsd  %xmm12, %xmm14          # vyR^2
    addsd  %xmm14, %xmm15
    movapd %xmm13, %xmm14
    mulsd  %xmm13, %xmm14          # vzR^2
    addsd  %xmm14, %xmm15          # u2R
    movapd %xmm4, %xmm14
    mulsd  .LC05(%rip), %xmm14     # 0.5*rR
    mulsd  %xmm15, %xmm14          # *u2R
    addsd  48(%rsi), %xmm14        # + rhoeR
    movsd  %xmm14, 112(%rsp)       # UR4
    addsd  %xmm6, %xmm14
    mulsd  %xmm5, %xmm14
    movsd  %xmm14, 152(%rsp)       # FR4

    /* ---- hybrid shock detection ---- */
    test   %r8, %r8
    jz     .Lstd
    mov    (%rcx), %rax            # shock[f]
    or     8(%rcx), %rax           # shock[f+1]
    jz     .Lstd
    pxor   %xmm0, %xmm0
    comisd %xmm0, %xmm10           # SL > 0 ?
    ja     .LcopyFL
    comisd %xmm0, %xmm11           # SR < 0 ?
    jb     .LcopyFR
    /* HLL: F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movapd %xmm11, %xmm12
    subsd  %xmm10, %xmm12          # SR - SL
    movapd %xmm11, %xmm13
    mulsd  %xmm10, %xmm13          # SR*SL
    movsd  40(%rsp), %xmm14
    mulsd  %xmm11, %xmm14
    movsd  120(%rsp), %xmm15
    mulsd  %xmm10, %xmm15
    subsd  %xmm15, %xmm14
    movsd  80(%rsp), %xmm15
    subsd  (%rsp), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm14
    divsd  %xmm12, %xmm14
    movsd  %xmm14, (%r9)
    movsd  48(%rsp), %xmm14
    mulsd  %xmm11, %xmm14
    movsd  128(%rsp), %xmm15
    mulsd  %xmm10, %xmm15
    subsd  %xmm15, %xmm14
    movsd  88(%rsp), %xmm15
    subsd  8(%rsp), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm14
    divsd  %xmm12, %xmm14
    movsd  %xmm14, 8(%r9)
    movsd  56(%rsp), %xmm14
    mulsd  %xmm11, %xmm14
    movsd  136(%rsp), %xmm15
    mulsd  %xmm10, %xmm15
    subsd  %xmm15, %xmm14
    movsd  96(%rsp), %xmm15
    subsd  16(%rsp), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm14
    divsd  %xmm12, %xmm14
    movsd  %xmm14, 16(%r9)
    movsd  64(%rsp), %xmm14
    mulsd  %xmm11, %xmm14
    movsd  144(%rsp), %xmm15
    mulsd  %xmm10, %xmm15
    subsd  %xmm15, %xmm14
    movsd  104(%rsp), %xmm15
    subsd  24(%rsp), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm14
    divsd  %xmm12, %xmm14
    movsd  %xmm14, 24(%r9)
    movsd  72(%rsp), %xmm14
    mulsd  %xmm11, %xmm14
    movsd  152(%rsp), %xmm15
    mulsd  %xmm10, %xmm15
    subsd  %xmm15, %xmm14
    movsd  112(%rsp), %xmm15
    subsd  32(%rsp), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm14
    divsd  %xmm12, %xmm14
    movsd  %xmm14, 32(%r9)
    jmp    .Lnext

    /* ---- standard (HLLC) path ---- */
.Lstd:
    pxor   %xmm0, %xmm0
    comisd %xmm0, %xmm10           # SL >= 0 ?
    jae    .LcopyFL
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
            / (rR*(SR-uR) - rL*(SL-uL)) */
    movapd %xmm11, %xmm13
    subsd  %xmm5, %xmm13           # nR = SR - uR
    movapd %xmm10, %xmm12
    subsd  %xmm2, %xmm12           # nL = SL - uL
    movapd %xmm4, %xmm14
    mulsd  %xmm5, %xmm14           # rR*uR
    movapd %xmm1, %xmm15
    mulsd  %xmm2, %xmm15           # rL*uL
    movapd %xmm14, %xmm7
    mulsd  %xmm13, %xmm7           # rR*uR*(SR-uR)
    movapd %xmm15, %xmm8
    mulsd  %xmm12, %xmm8           # rL*uL*(SL-uL)
    subsd  %xmm8, %xmm7
    movapd %xmm4, %xmm14
    mulsd  %xmm13, %xmm14          # rR*(SR-uR)
    movapd %xmm1, %xmm15
    mulsd  %xmm12, %xmm15          # rL*(SL-uL)
    subsd  %xmm15, %xmm14          # denom
    addsd  %xmm3, %xmm7
    subsd  %xmm6, %xmm7            # numer
    divsd  %xmm14, %xmm7           # qs
    movapd %xmm10, %xmm8
    subsd  %xmm7, %xmm8            # dL = SL - qs
    movapd %xmm11, %xmm9
    subsd  %xmm7, %xmm9            # dR = SR - qs
    /* ps = rL*nL*(qs-uL) + pL */
    movapd %xmm7, %xmm0
    subsd  %xmm2, %xmm0            # qs - uL
    movapd %xmm12, %xmm14
    mulsd  %xmm1, %xmm14           # rL*nL
    mulsd  %xmm0, %xmm14           # *(qs-uL)
    addsd  %xmm3, %xmm14           # ps
    pxor   %xmm0, %xmm0
    comisd %xmm0, %xmm7            # qs >= 0 ?
    jae    .Lleftstar
    comisd %xmm0, %xmm11           # SR >= 0 ?
    jae    .Lrightstar
    jmp    .LcopyFR

.Lleftstar:
    lea    (%rsp), %rbx            # U = UL, FF = FL
    movapd %xmm10, %xmm15          # S = SL
    /* w = (ps*qs - pL*uL) / dL */
    movapd %xmm14, %xmm0
    mulsd  %xmm7, %xmm0            # ps*qs
    movapd %xmm3, %xmm14
    mulsd  %xmm2, %xmm14           # pL*uL
    subsd  %xmm14, %xmm0
    divsd  %xmm8, %xmm0            # w
    jmp    .Ltail

.Lrightstar:
    lea    80(%rsp), %rbx          # U = UR, FF = FR
    movapd %xmm11, %xmm15          # S = SR
    movapd %xmm13, %xmm12          # n = nR
    movapd %xmm9, %xmm8            # d = dR
    movapd %xmm14, %xmm0
    mulsd  %xmm7, %xmm0            # ps*qs
    movapd %xmm6, %xmm14
    mulsd  %xmm5, %xmm14           # pR*uR
    subsd  %xmm14, %xmm0
    divsd  %xmm8, %xmm0            # w
    /* fall through */

.Ltail:
    /* %xmm12 = n, %xmm8 = d, %xmm15 = S, %xmm7 = qs, %xmm0 = w, %rbx = U */
    movsd  (%rbx), %xmm1
    mulsd  %xmm12, %xmm1
    divsd  %xmm8, %xmm1            # US0
    movapd %xmm1, %xmm2
    subsd  (%rbx), %xmm2           # US0 - U0
    mulsd  %xmm15, %xmm2
    addsd  40(%rbx), %xmm2
    movsd  %xmm2, (%r9)            # F0
    mulsd  %xmm7, %xmm1            # US1 = US0*qs
    subsd  8(%rbx), %xmm1
    mulsd  %xmm15, %xmm1
    addsd  48(%rbx), %xmm1
    movsd  %xmm1, 8(%r9)           # F1
    movsd  16(%rbx), %xmm1
    mulsd  %xmm12, %xmm1
    divsd  %xmm8, %xmm1            # US2
    subsd  16(%rbx), %xmm1
    mulsd  %xmm15, %xmm1
    addsd  56(%rbx), %xmm1
    movsd  %xmm1, 16(%r9)          # F2
    movsd  24(%rbx), %xmm1
    mulsd  %xmm12, %xmm1
    divsd  %xmm8, %xmm1            # US3
    subsd  24(%rbx), %xmm1
    mulsd  %xmm15, %xmm1
    addsd  64(%rbx), %xmm1
    movsd  %xmm1, 24(%r9)          # F3
    movsd  32(%rbx), %xmm1
    mulsd  %xmm12, %xmm1
    divsd  %xmm8, %xmm1            # U4*n/d
    addsd  %xmm0, %xmm1            # + w  => US4
    subsd  32(%rbx), %xmm1
    mulsd  %xmm15, %xmm1
    addsd  72(%rbx), %xmm1
    movsd  %xmm1, 32(%r9)          # F4
    jmp    .Lnext

.LcopyFL:
    movups 40(%rsp), %xmm1
    movups %xmm1, (%r9)
    movups 56(%rsp), %xmm1
    movups %xmm1, 16(%r9)
    movsd  72(%rsp), %xmm1
    movsd  %xmm1, 32(%r9)
    jmp    .Lnext

.LcopyFR:
    movups 120(%rsp), %xmm1
    movups %xmm1, (%r9)
    movups 136(%rsp), %xmm1
    movups %xmm1, 16(%r9)
    movsd  152(%rsp), %xmm1
    movsd  %xmm1, 32(%r9)
    jmp    .Lnext

.Lzero:
    pxor   %xmm1, %xmm1
    movups %xmm1, (%r9)
    movups %xmm1, 16(%r9)
    movsd  %xmm1, 32(%r9)
    /* fall through */

.Lnext:
    add    $56, %rdx
    add    $56, %rsi
    add    $8, %rcx
    add    $40, %r9
    dec    %r10
    jnz    .Lloop

    add    $176, %rsp
    pop    %rbx
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.LC05:
    .double 0.5
