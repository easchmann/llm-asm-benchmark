```asm
    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* Jump to the zero-flux path only when 0 < value < tiny. */
.macro CHECK_TINY_RANGE memop
    vmovsd  \memop, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jbe     97f
    vucomisd %xmm1, %xmm0
    ja      .Ltiny_zero
97:
.endm

/*
 * Compute a side's sound speed, conserved state and physical flux.
 * Stack layout:
 *   left  U:   0..32
 *   right U:  40..72
 *   left  F:  80..112
 *   right F: 120..152
 *   left  a: 160, right a: 168
 */
.macro COMPUTE_SIDE base,uoff,foff,aoff
    vmovsd  0(\base), %xmm1              /* rho */
    vmovsd  8(\base), %xmm2              /* u */
    vmovsd  16(\base), %xmm3             /* v */
    vmovsd  24(\base), %xmm4             /* w */
    vmovsd  32(\base), %xmm5             /* pressure */
    vmovsd  48(\base), %xmm6             /* internal energy / volume */
    vmovsd  40(\base), %xmm7             /* gamma */

    vmulsd  %xmm5, %xmm7, %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7
    vmovsd  %xmm7, \aoff(%rsp)

    vmovsd  %xmm1, \uoff(%rsp)
    vmulsd  %xmm2, %xmm1, %xmm8          /* rho*u */
    vmovsd  %xmm8, \uoff+8(%rsp)
    vmulsd  %xmm3, %xmm1, %xmm9          /* rho*v */
    vmovsd  %xmm9, \uoff+16(%rsp)
    vmulsd  %xmm4, %xmm1, %xmm10         /* rho*w */
    vmovsd  %xmm10, \uoff+24(%rsp)

    vmulsd  %xmm2, %xmm2, %xmm11
    vmulsd  %xmm3, %xmm3, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm4, %xmm4, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm1, %xmm13, %xmm12        /* rho*0.5 */
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11        /* E */
    vmovsd  %xmm11, \uoff+32(%rsp)

    vmovsd  %xmm8, \foff(%rsp)
    vmulsd  %xmm2, %xmm8, %xmm12
    vaddsd  %xmm5, %xmm12, %xmm12
    vmovsd  %xmm12, \foff+8(%rsp)
    vmulsd  %xmm3, %xmm8, %xmm12
    vmovsd  %xmm12, \foff+16(%rsp)
    vmulsd  %xmm4, %xmm8, %xmm12
    vmovsd  %xmm12, \foff+24(%rsp)
    vaddsd  %xmm5, %xmm11, %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vmovsd  %xmm12, \foff+32(%rsp)
.endm

    .p2align 4
spark_riemann:
    subq    $256, %rsp

    movq    %rdx, %r10                  /* current left state: qp + 56*f */
    leaq    56(%rsi), %r11              /* current right state */
    addq    $1, %rdi                    /* number of faces */
    vmovsd  .LC_half(%rip), %xmm13

.Lface_loop:
    CHECK_TINY_RANGE 0(%r10)
    CHECK_TINY_RANGE 32(%r10)
    CHECK_TINY_RANGE 0(%r11)
    CHECK_TINY_RANGE 32(%r11)

    COMPUTE_SIDE %r10, 0, 80, 160
    COMPUTE_SIDE %r11, 40, 120, 168

    /* Davis wave-speed estimates. */
    vmovsd  8(%r10), %xmm1
    vmovsd  160(%rsp), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm3         /* uL - aL */
    vaddsd  %xmm2, %xmm1, %xmm4         /* uL + aL */

    vmovsd  8(%r11), %xmm5
    vmovsd  168(%rsp), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm7         /* uR - aR */
    vaddsd  %xmm6, %xmm5, %xmm8         /* uR + aR */

    vminsd  %xmm7, %xmm3, %xmm3         /* SL */
    vmaxsd  %xmm8, %xmm4, %xmm4         /* SR */
    vmovsd  %xmm3, 176(%rsp)
    vmovsd  %xmm4, 184(%rsp)

    testq   %r8, %r8
    je      .Lhllc
    movq    (%rcx), %rax
    orq     8(%rcx), %rax
    jne     .Lhlle

.Lhllc:
    vmovsd  176(%rsp), %xmm1
    vxorpd  %xmm14, %xmm14, %xmm14
    vucomisd %xmm14, %xmm1
    jae     .Lstore_left_flux           /* SL >= 0 */

    /*
     * qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
     *      / (rhoR*(SR-uR) - rhoL*(SL-uL))
     */
    vmovsd  8(%r11), %xmm1
    vmovsd  184(%rsp), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm1         /* SR-uR */

    vmovsd  40(%rsp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         /* rhoR*(SR-uR) */
    vmovsd  48(%rsp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3         /* rhoR*uR*(SR-uR) */

    vmovsd  8(%r10), %xmm4
    vmovsd  176(%rsp), %xmm5
    vsubsd  %xmm4, %xmm5, %xmm4         /* SL-uL */

    vmovsd  0(%rsp), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6         /* rhoL*(SL-uL) */
    vmovsd  8(%rsp), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7         /* rhoL*uL*(SL-uL) */

    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  32(%r10), %xmm3, %xmm3
    vsubsd  32(%r11), %xmm3, %xmm3
    vsubsd  %xmm6, %xmm2, %xmm2
    vdivsd  %xmm2, %xmm3, %xmm3         /* qs */
    vmovsd  %xmm3, 192(%rsp)

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    vmovsd  8(%r10), %xmm7
    vsubsd  %xmm7, %xmm3, %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  32(%r10), %xmm7, %xmm7
    vmovsd  %xmm7, 200(%rsp)

    vmovsd  192(%rsp), %xmm1            /* qs */
    vmovsd  184(%rsp), %xmm2            /* SR */
    vxorpd  %xmm14, %xmm14, %xmm14
    vucomisd %xmm14, %xmm1
    jae     .Lhllc_left                 /* qs >= 0 */
    vucomisd %xmm14, %xmm2
    jae     .Lhllc_right                /* qs < 0 && SR >= 0 */
    jmp     .Lstore_right_flux          /* SR < 0 */

.Lhllc_left:
    leaq    0(%rsp), %rax               /* left U */
    leaq    80(%rsp), %rdx              /* left F */
    movq    %r10, %rsi                  /* left primitive state */
    vmovsd  176(%rsp), %xmm2            /* S = SL */
    jmp     .Lhllc_selected

.Lhllc_right:
    leaq    40(%rsp), %rax              /* right U */
    leaq    120(%rsp), %rdx             /* right F */
    movq    %r11, %rsi                  /* right primitive state */
    vmovsd  184(%rsp), %xmm2            /* S = SR */

.Lhllc_selected:
    /* r = (S-u)/(S-qs) */
    vmovsd  192(%rsp), %xmm4            /* qs */
    vsubsd  %xmm4, %xmm2, %xmm5         /* S-qs */
    vmovsd  8(%rsi), %xmm1              /* u */
    vsubsd  %xmm1, %xmm2, %xmm3
    vdivsd  %xmm5, %xmm3, %xmm3         /* r */

    /* Star state. */
    vmovsd  0(%rax), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6         /* rho*r */

    vmulsd  %xmm4, %xmm6, %xmm7         /* rho*r*qs */

    vmovsd  16(%rax), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8         /* rho*v*r */

    vmovsd  24(%rax), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9         /* rho*w*r */

    vmovsd  32(%rax), %xmm10
    vmulsd  %xmm3, %xmm10, %xmm10       /* E*r */

    vmovsd  200(%rsp), %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11       /* ps*qs */
    vmovsd  32(%rsi), %xmm12
    vmulsd  %xmm1
