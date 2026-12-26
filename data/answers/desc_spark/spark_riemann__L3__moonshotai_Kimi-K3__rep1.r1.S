    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* Jump to the zero-flux path only when 0 < value < tiny.
   %xmm0 holds tiny for the whole function. */
.macro CHECK_TINY_RANGE memop
    vmovsd  \memop, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1             /* value ? 0 */
    jbe     97f                       /* value <= 0: not in range */
    vucomisd %xmm1, %xmm0             /* tiny ? value */
    ja      .Ltiny_zero               /* tiny > value: zero flux */
97:
.endm

/*
 * Compute one side's sound speed, conserved state and physical flux.
 * Stack layout (offsets from %rsp):
 *   left  U:   0..32     right U:   40..72
 *   left  F:  80..112    right F:  120..152
 *   left  a: 160         right a:  168
 *   SL: 176  SR: 184  qs: 192  ps: 200
 */
.macro COMPUTE_SIDE base,uoff,foff,aoff
    vmovsd  0(\base), %xmm1           /* rho */
    vmovsd  8(\base), %xmm2           /* u */
    vmovsd  16(\base), %xmm3          /* v */
    vmovsd  24(\base), %xmm4          /* w */
    vmovsd  32(\base), %xmm5          /* pressure */
    vmovsd  48(\base), %xmm6          /* internal energy per volume */
    vmovsd  40(\base), %xmm7          /* gamma */

    vmulsd  %xmm5, %xmm7, %xmm7       /* gamma*p */
    vdivsd  %xmm1, %xmm7, %xmm7       /* gamma*p/rho */
    vsqrtsd %xmm7, %xmm7, %xmm7       /* sound speed */
    vmovsd  %xmm7, \aoff(%rsp)

    vmovsd  %xmm1, \uoff(%rsp)        /* U0 = rho */
    vmulsd  %xmm2, %xmm1, %xmm8       /* rho*u */
    vmovsd  %xmm8, \uoff+8(%rsp)      /* U1 */
    vmulsd  %xmm3, %xmm1, %xmm9       /* rho*v */
    vmovsd  %xmm9, \uoff+16(%rsp)     /* U2 */
    vmulsd  %xmm4, %xmm1, %xmm10      /* rho*w */
    vmovsd  %xmm10, \uoff+24(%rsp)    /* U3 */

    vmulsd  %xmm2, %xmm2, %xmm11      /* u^2 */
    vmulsd  %xmm3, %xmm3, %xmm12      /* v^2 */
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm4, %xmm4, %xmm12      /* w^2 */
    vaddsd  %xmm12, %xmm11, %xmm11    /* u^2+v^2+w^2 */
    vmulsd  %xmm1, %xmm13, %xmm12     /* 0.5*rho (xmm13 = 0.5) */
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11     /* E */
    vmovsd  %xmm11, \uoff+32(%rsp)    /* U4 */

    vmovsd  %xmm8, \foff(%rsp)        /* F0 = rho*u */
    vmulsd  %xmm2, %xmm8, %xmm12      /* rho*u*u */
    vaddsd  %xmm5, %xmm12, %xmm12     /* + p */
    vmovsd  %xmm12, \foff+8(%rsp)     /* F1 */
    vmulsd  %xmm3, %xmm8, %xmm12      /* rho*u*v */
    vmovsd  %xmm12, \foff+16(%rsp)    /* F2 */
    vmulsd  %xmm4, %xmm8, %xmm12      /* rho*u*w */
    vmovsd  %xmm12, \foff+24(%rsp)    /* F3 */
    vaddsd  %xmm5, %xmm11, %xmm12     /* E+p */
    vmulsd  %xmm2, %xmm12, %xmm12     /* (E+p)*u */
    vmovsd  %xmm12, \foff+32(%rsp)    /* F4 */
.endm

/* One HLLE blended component; %xmm2=SL %xmm3=SR %xmm4=SR*SL %xmm5=SR-SL. */
.macro HLLE_COMP off
    vmovsd  80+\off(%rsp), %xmm6      /* FL */
    vmulsd  %xmm3, %xmm6, %xmm6       /* SR*FL */
    vmovsd  120+\off(%rsp), %xmm7     /* FR */
    vmulsd  %xmm2, %xmm7, %xmm7       /* SL*FR */
    vsubsd  %xmm7, %xmm6, %xmm6       /* SR*FL - SL*FR */
    vmovsd  40+\off(%rsp), %xmm7      /* UR */
    vsubsd  0+\off(%rsp), %xmm7, %xmm7 /* UR - UL */
    vmulsd  %xmm4, %xmm7, %xmm7       /* SR*SL*(UR-UL) */
    vaddsd  %xmm7, %xmm6, %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, \off(%r9)
.endm

    .p2align 4
spark_riemann:
    subq    $256, %rsp

    movq    %rdx, %r10                /* left state:  qp + 56*f  (cell f-1) */
    leaq    56(%rsi), %r11            /* right state: qm + 56*(f+1) (cell f) */
    addq    $1, %rdi                  /* number of faces = n+1 */
    vmovsd  .LC_half(%rip), %xmm13

.Lface_loop:
    CHECK_TINY_RANGE 0(%r10)          /* rhoL */
    CHECK_TINY_RANGE 32(%r10)         /* pL */
    CHECK_TINY_RANGE 0(%r11)          /* rhoR */
    CHECK_TINY_RANGE 32(%r11)         /* pR */

    COMPUTE_SIDE %r10, 0, 80, 160
    COMPUTE_SIDE %r11, 40, 120, 168

    /* Davis wave-speed estimates. */
    vmovsd  8(%r10), %xmm1            /* uL */
    vmovsd  160(%rsp), %xmm2          /* aL */
    vsubsd  %xmm2, %xmm1, %xmm3       /* uL - aL */
    vaddsd  %xmm2, %xmm1, %xmm4       /* uL + aL */

    vmovsd  8(%r11), %xmm5            /* uR */
    vmovsd  168(%rsp), %xmm6          /* aR */
    vsubsd  %xmm6, %xmm5, %xmm7       /* uR - aR */
    vaddsd  %xmm6, %xmm5, %xmm8       /* uR + aR */

    vminsd  %xmm7, %xmm3, %xmm3       /* SL */
    vmaxsd  %xmm8, %xmm4, %xmm4       /* SR */
    vmovsd  %xmm3, 176(%rsp)
    vmovsd  %xmm4, 184(%rsp)

    testq   %r8, %r8                  /* hybrid? */
    je      .Lhllc
    movq    (%rcx), %rax              /* shock flag of cell f-1 */
    orq     8(%rcx), %rax             /* shock flag of cell f */
    jne     .Lhlle

.Lhllc:
    vmovsd  176(%rsp), %xmm1          /* SL */
    vxorpd  %xmm14, %xmm14, %xmm14
    vucomisd %xmm14, %xmm1
    jae     .Lstore_left_flux         /* SL >= 0 */

    /*
     * qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
     *      / (rhoR*(SR-uR) - rhoL*(SL-uL))
     */
    vmovsd  8(%r11), %xmm1            /* uR */
    vmovsd  184(%rsp), %xmm2          /* SR */
    vsubsd  %xmm1, %xmm2, %xmm1       /* SR - uR */

    vmovsd  40(%rsp), %xmm2           /* rhoR */
    vmulsd  %xmm1, %xmm2, %xmm2       /* rhoR*(SR-uR) */
    vmovsd  48(%rsp), %xmm3           /* rhoR*uR */
    vmulsd  %xmm1, %xmm3, %xmm3       /* rhoR*uR*(SR-uR) */

    vmovsd  8(%r10), %xmm4            /* uL */
    vmovsd  176(%rsp), %xmm5          /* SL */
    vsubsd  %xmm4, %xmm5, %xmm4       /* SL - uL */

    vmovsd  0(%rsp), %xmm6            /* rhoL */
    vmulsd  %xmm4, %xmm6, %xmm6       /* rhoL*(SL-uL) */
    vmovsd  8(%rsp), %xmm7            /* rhoL*uL */
    vmulsd  %xmm4, %xmm7, %xmm7       /* rhoL*uL*(SL-uL) */

    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  32(%r10), %xmm3, %xmm3    /* + pL */
    vsubsd  32(%r11), %xmm3, %xmm3    /* - pR */
    vsubsd  %xmm6, %xmm2, %xmm2       /* denominator */
    vdivsd  %xmm2, %xmm3, %xmm3       /* qs */
    vmovsd  %xmm3, 192(%rsp)

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    vmovsd  8(%r10), %xmm7            /* uL */
    vsubsd  %xmm7, %xmm3, %xmm7       /* qs - uL */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  32(%r10), %xmm7, %xmm7
    vmovsd  %xmm7, 200(%rsp)

    vmovsd  192(%rsp), %xmm1          /* qs */
    vxorpd  %xmm14, %xmm14, %xmm14
    vucomisd %xmm14, %xmm1
    jae     .Lhllc_left               /* qs >= 0 */
    vmovsd  184(%rsp), %xmm2          /* SR */
    vucomisd %xmm14, %xmm2
    jae     .Lhllc_right              /* qs < 0 && SR >= 0 */
    jmp     .Lstore_right_flux        /* SR < 0 */

.Lhllc_left:
    leaq    0(%rsp), %rax             /* left U */
    leaq    80(%rsp), %rdx            /* left F */
    movq    %r10, %rsi                /* left primitive state */
    vmovsd  176(%rsp), %xmm2          /* S = SL */
    jmp     .Lhllc_selected

.Lhllc_right:
    leaq    40(%rsp), %rax            /* right U */
    leaq    120(%rsp), %rdx           /* right F */
    movq    %r11, %rsi                /* right primitive state */
    vmovsd  184(%rsp), %xmm2          /* S = SR */

.Lhllc_selected:
    /* %xmm2 = S, %rax -> U, %rdx -> F, %rsi -> primitive state */
    vmovsd  192(%rsp), %xmm4          /* qs */
    vsubsd  %xmm4, %xmm2, %xmm5       /* S - qs */
    vmovsd  8(%rsi), %xmm1            /* u */
    vsubsd  %xmm1, %xmm2, %xmm3       /* S - u */
    vdivsd  %xmm5, %xmm3, %xmm3       /* r = (S-u)/(S-qs) */

    /* star0 = rho*r ; flux0 = F0 + S*(star0 - U0) */
    vmovsd  0(%rax), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6       /* star0 = rho*r */
    vmovsd  %xmm6, %xmm7
    vsubsd  0(%rax), %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  0(%rdx), %xmm7, %xmm7
    vmovsd  %xmm7, 0(%r9)

    /* star1 = rho*r*qs = star0*qs */
    vmulsd  %xmm4, %xmm6, %xmm7
    vsubsd  8(%rax), %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  8(%rdx), %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r9)

    /* star2 = rho*v*r = U2*r */
    vmovsd  16(%rax), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vsubsd  16(%rax), %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  16(%rdx), %xmm7, %xmm7
    vmovsd  %xmm7, 16(%r9)

    /* star3 = rho*w*r = U3*r */
    vmovsd  24(%rax), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vsubsd  24(%rax), %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  24(%rdx), %xmm7, %xmm7
    vmovsd  %xmm7, 24(%r9)

    /* star4 = E*r + (ps*qs - p*u)/(S-qs) */
    vmovsd  200(%rsp), %xmm7          /* ps */
    vmulsd  %xmm4, %xmm7, %xmm7       /* ps*qs */
    vmovsd  32(%rsi), %xmm8           /* p */
    vmulsd  %xmm1, %xmm8, %xmm8       /* p*u */
    vsubsd  %xmm8, %xmm7, %xmm7       /* ps*qs - p*u */
    vdivsd  %xmm5, %xmm7, %xmm7       /* /(S-qs) */
    vmovsd  32(%rax), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8       /* E*r */
    vaddsd  %xmm8, %xmm7, %xmm7       /* star4 */
    vsubsd  32(%rax), %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  32(%rdx), %xmm7, %xmm7
    vmovsd  %xmm7, 32(%r9)
    jmp     .Lnext_face

.Lhlle:
    vxorpd  %xmm14, %xmm14, %xmm14
    vmovsd  176(%rsp), %xmm1          /* SL */
    vucomisd %xmm14, %xmm1
    ja      .Lstore_left_flux         /* SL > 0 */
    vmovsd  184(%rsp), %xmm1          /* SR */
    vucomisd %xmm14, %xmm1
    jb      .Lstore_right_flux        /* SR < 0 */

    /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    vmovsd  176(%rsp), %xmm2          /* SL */
    vmovsd  184(%rsp), %xmm3          /* SR */
    vmulsd  %xmm3, %xmm2, %xmm4       /* SR*SL */
    vsubsd  %xmm2, %xmm3, %xmm5       /* SR - SL */
    HLLE_COMP 0
    HLLE_COMP 8
    HLLE_COMP 16
    HLLE_COMP 24
    HLLE_COMP 32
    jmp     .Lnext_face

.Lstore_left_flux:
    vmovupd 80(%rsp), %xmm1
    vmovupd %xmm1, 0(%r9)
    vmovupd 96(%rsp), %xmm1
    vmovupd %xmm1, 16(%r9)
    vmovsd  112(%rsp), %xmm1
    vmovsd  %xmm1, 32(%r9)
    jmp     .Lnext_face

.Lstore_right_flux:
    vmovupd 120(%rsp), %xmm1
    vmovupd %xmm1, 0(%r9)
    vmovupd 136(%rsp), %xmm1
    vmovupd %xmm1, 16(%r9)
    vmovsd  152(%rsp), %xmm1
    vmovsd  %xmm1, 32(%r9)
    jmp     .Lnext_face

.Ltiny_zero:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovupd %xmm1, 0(%r9)
    vmovupd %xmm1, 16(%r9)
    vmovsd  %xmm1, 32(%r9)

.Lnext_face:
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rcx
    addq    $40, %r9
    subq    $1, %rdi
    jne     .Lface_loop

    addq    $256, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
