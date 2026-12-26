/* ---------------------------------------------------------------------------
   spark_weno -- WENO5 reconstruction with a smoothness-based limiter.

   void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)

   System V AMD64:
     n          -> rdi
     q          -> rsi
     flat       -> rdx
     smalldens  -> xmm0
     smallpres  -> xmm1
     qm         -> rcx
     qp         -> r8

   Leaf function: no calls, no stack frame.
--------------------------------------------------------------------------- */

    .text
    .globl  spark_weno
    .type   spark_weno, @function
    .p2align 4
spark_weno:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbp              /* loop counter (counts cells down) */
    mov     %rcx, %rbx              /* qm pointer */
    mov     %r8,  %rax              /* qp pointer */
    movq    %xmm0, %r9              /* smalldens (bit pattern in GPR) */
    movq    %xmm1, %r10             /* smallpres (bit pattern in GPR) */

    /* stencil source pointers: p_k = &Q(i-2+k, 0), k = 0..4 */
    lea     56(%rsi),  %r12         /* s1: Q(i-1) */
    lea     112(%rsi), %r13         /* s2: Q(i) */
    lea     168(%rsi), %r14         /* s3: Q(i+1) */
    lea     224(%rsi), %r15         /* s4: Q(i+2) */
    /* %rsi stays            -> s0: Q(i-2) */

.Lcell:
    movl    $7, %edi                /* 7 variables per cell */
    movsd   (%rdx), %xmm10          /* f = flat[i]  (kept in xmm10) */

.Lv:
    movsd   (%rsi), %xmm0           /* s0 */
    movsd   (%r12), %xmm1           /* s1 */
    movsd   (%r13), %xmm2           /* s2 */
    movsd   (%r14), %xmm3           /* s3 */
    movsd   (%r15), %xmm4           /* s4 */

    /* -------------------- beta1 -------------------- */
    /* t = s0 - 2*s1 + s2 ;  u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5            /* 2*s1 (exact) */
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6            /* s0 - 2*s1 */
    addsd   %xmm2, %xmm6            /* t1 */
    addsd   %xmm5, %xmm5            /* 4*s1 (exact) */
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7            /* s0 - 4*s1 */
    movsd   %xmm2, %xmm5
    mulsd   .LC3(%rip), %xmm5       /* 3*s2 */
    addsd   %xmm5, %xmm7            /* u1 */
    mulsd   %xmm6, %xmm6            /* t1*t1 */
    mulsd   .LC13_12(%rip), %xmm6
    mulsd   %xmm7, %xmm7            /* u1*u1 */
    mulsd   .LC025(%rip), %xmm7
    addsd   %xmm6, %xmm7            /* b1 */

    /* -------------------- beta2 -------------------- */
    /* t = s1 - 2*s2 + s3 ;  u = s1 - s3 */
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5            /* 2*s2 */
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6            /* s1 - 2*s2 */
    addsd   %xmm3, %xmm6            /* t2 */
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5            /* u2 */
    mulsd   %xmm6, %xmm6
    mulsd   .LC13_12(%rip), %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .LC025(%rip), %xmm5
    addsd   %xmm5, %xmm6            /* b2 */
    movsd   %xmm6, %xmm8

    /* -------------------- beta3 -------------------- */
    /* t = s2 - 2*s3 + s4 ;  u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm3, %xmm5
    addsd   %xmm3, %xmm5            /* 2*s3 */
    movsd   %xmm2, %xmm11
    subsd   %xmm5, %xmm11           /* s2 - 2*s3 */
    addsd   %xmm4, %xmm11           /* t3 */
    addsd   %xmm5, %xmm5            /* 4*s3 */
    movsd   %xmm2, %xmm6
    mulsd   .LC3(%rip), %xmm6       /* 3*s2 */
    subsd   %xmm5, %xmm6            /* 3*s2 - 4*s3 */
    addsd   %xmm4, %xmm6            /* u3 */
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12(%rip), %xmm11
    mulsd   %xmm6, %xmm6
    mulsd   .LC025(%rip), %xmm6
    addsd   %xmm6, %xmm11           /* b3 */
    movsd   %xmm11, %xmm9

    /* -------------------- tau = |b1 - b3| -------------------- */
    movsd   %xmm7, %xmm5
    subsd   %xmm9, %xmm5
    vandpd  .LCabs(%rip), %xmm5, %xmm5

    /* b_k tick = 1 + tau / (b_k + 1e-36) */
    addsd   .LC1em36(%rip), %xmm7
    movsd   %xmm5, %xmm6
    divsd   %xmm7, %xmm6
    addsd   .LCone(%rip), %xmm6
    movsd   %xmm6, %xmm7            /* b1 tick */

    addsd   .LC1em36(%rip), %xmm8
    movsd   %xmm5, %xmm6
    divsd   %xmm8, %xmm6
    addsd   .LCone(%rip), %xmm6
    movsd   %xmm6, %xmm8            /* b2 tick */

    addsd   .LC1em36(%rip), %xmm9
    movsd   %xmm5, %xmm6
    divsd   %xmm9, %xmm6
    addsd   .LCone(%rip), %xmm6
    movsd   %xmm6, %xmm9            /* b3 tick */

    /* -------------------- up -------------------- */
    /* a1 = 0.1*b1 ; a2 = 0.6*b2 ; a3 = 0.3*b3 */
    movsd   %xmm7, %xmm11
    mulsd   .LCp1(%rip), %xmm11
    movsd   %xmm8, %xmm12
    mulsd   .LCp6(%rip), %xmm12
    movsd   %xmm9, %xmm13
    mulsd   .LCp3(%rip), %xmm13
    movsd   %xmm11, %xmm6
    addsd   %xmm12, %xmm6
    addsd   %xmm13, %xmm6           /* a1 + a2 + a3 */
    movsd   .LCone(%rip), %xmm14
    divsd   %xmm6, %xmm14           /* inv = 1 / (a1+a2+a3) */
    mulsd   %xmm14, %xmm11          /* inv*a1 */
    mulsd   %xmm14, %xmm12          /* inv*a2 */
    mulsd   %xmm14, %xmm13          /* inv*a3 */

    /* P0 = (2/6*s0 + -7/6*s1) + 11/6*s2 */
    movsd   %xmm0, %xmm6
    mulsd   .LC2_6(%rip), %xmm6
    movsd   %xmm1, %xmm5
    mulsd   .LCm7_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm2, %xmm5
    mulsd   .LC11_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm11, %xmm15
    mulsd   %xmm6, %xmm15           /* term1 */

    /* P1 = (-1/6*s1 + 5/6*s2) + 2/6*s3 */
    movsd   %xmm1, %xmm6
    mulsd   .LCm1_6(%rip), %xmm6
    movsd   %xmm2, %xmm5
    mulsd   .LC5_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm3, %xmm5
    mulsd   .LC2_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm12, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm15           /* term1 + term2 */

    /* P2 = (2/6*s2 + 5/6*s3) + -1/6*s4 */
    movsd   %xmm2, %xmm6
    mulsd   .LC2_6(%rip), %xmm6
    movsd   %xmm3, %xmm5
    mulsd   .LC5_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm4, %xmm5
    mulsd   .LCm1_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm13, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm15           /* raw up */

    /* up = f*up + (1-f)*s2 */
    mulsd   %xmm10, %xmm15
    movsd   .LCone(%rip), %xmm5
    subsd   %xmm10, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm15           /* up final */

    /* -------------------- um -------------------- */
    /* a1 = 0.3*b1 ; a2 = 0.6*b2 ; a3 = 0.1*b3 */
    movsd   %xmm7, %xmm11
    mulsd   .LCp3(%rip), %xmm11
    movsd   %xmm8, %xmm12
    mulsd   .LCp6(%rip), %xmm12
    movsd   %xmm9, %xmm13
    mulsd   .LCp1(%rip), %xmm13
    movsd   %xmm11, %xmm6
    addsd   %xmm12, %xmm6
    addsd   %xmm13, %xmm6           /* a1 + a2 + a3 */
    movsd   .LCone(%rip), %xmm14
    divsd   %xmm6, %xmm14           /* inv */
    mulsd   %xmm14, %xmm11          /* inv*a1 */
    mulsd   %xmm14, %xmm12          /* inv*a2 */
    mulsd   %xmm14, %xmm13          /* inv*a3 */

    /* P0m = (-1/6*s0 + 5/6*s1) + 2/6*s2 */
    movsd   %xmm0, %xmm6
    mulsd   .LCm1_6(%rip), %xmm6
    movsd   %xmm1, %xmm5
    mulsd   .LC5_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm2, %xmm5
    mulsd   .LC2_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm11, %xmm14
    mulsd   %xmm6, %xmm14           /* term1 */

    /* P1m = (2/6*s1 + 5/6*s2) + -1/6*s3 */
    movsd   %xmm1, %xmm6
    mulsd   .LC2_6(%rip), %xmm6
    movsd   %xmm2, %xmm5
    mulsd   .LC5_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm3, %xmm5
    mulsd   .LCm1_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm12, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm14           /* term1 + term2 */

    /* P2m = (11/6*s2 + -7/6*s3) + 2/6*s4 */
    movsd   %xmm2, %xmm6
    mulsd   .LC11_6(%rip), %xmm6
    movsd   %xmm3, %xmm5
    mulsd   .LCm7_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm4, %xmm5
    mulsd   .LC2_6(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm13, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm14           /* raw um */

    /* um = f*um + (1-f)*s2 */
    mulsd   %xmm10, %xmm14
    movsd   .LCone(%rip), %xmm5
    subsd   %xmm10, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm14           /* um final */

    /* -------------------- limiter -------------------- */
    /* clamp when product of the two differences is not positive */
    movsd   %xmm15, %xmm5
    subsd   %xmm2, %xmm5            /* up - s2 */
    movsd   %xmm2, %xmm6
    subsd   %xmm14, %xmm6           /* s2 - um */
    mulsd   %xmm6, %xmm5            /* product */
    xorps   %xmm6, %xmm6
    comisd  %xmm5, %xmm6            /* compare 0 with product */
    jae     .Lclamp                 /* product <= 0  ->  clamp */
    jmp     .Lstore

.Lclamp:
    movsd   %xmm2, %xmm15           /* up = s2 */
    movsd   %xmm2, %xmm14           /* um = s2 */

.Lstore:
    movsd   %xmm15, (%rax)
    movsd   %xmm14, (%rbx)

    addq    $8, %rsi
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    addq    $8, %rax
    addq    $8, %rbx
    subl    $1, %edi
    jne     .Lv

    addq    $8, %rdx                /* next flat[i] */

    /* -------------------- floor clamps -------------------- */
    /* qp cell i occupies bytes [rax-56, rax): DENS at -56, PRES at -24 */
    movq    %r9, %xmm1              /* smalldens for density floors */
    maxsd   -56(%rax), %xmm1
    movsd   %xmm1, -56(%rax)
    movq    %r10, %xmm1             /* smallpres for pressure floors */
    maxsd   -24(%rax), %xmm1
    movsd   %xmm1, -24(%rax)
    /* qm cell i analogously */
    movq    %r9, %xmm1              /* smalldens for density floors */
    maxsd   -56(%rbx), %xmm1
    movsd   %xmm1, -56(%rbx)
    movq    %r10, %xmm1             /* smallpres for pressure floors */
    maxsd   -24(%rbx), %xmm1
    movsd   %xmm1, -24(%rbx)

    subq    $1, %rbp
    jne     .Lcell

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   spark_weno, . - spark_weno

/* ---------------------------------------------------------------------------
   constants
--------------------------------------------------------------------------- */
    .section .rodata
    .p2align 4
.LC13_12:   .double 1.0833333333333333      /* 13.0 / 12.0 */
.LC025:     .double 0.25                    /* 0.25 */
.LC3:       .double 3.0
.LC1em36:   .double 1e-36
.LCone:     .double 1.0
.LCp1:      .double 0.1
.LCp6:      .double 0.6
.LCp3:      .double 0.3
.LC2_6:     .double 0.33333333333333331     /* 2.0 / 6.0 */
.LCm7_6:    .double -1.1666666666666667     /* -7.0 / 6.0 */
.LC11_6:    .double 1.8333333333333333      /* 11.0 / 6.0 */
.LCm1_6:    .double -0.16666666666666666    /* -1.0 / 6.0 */
.LC5_6:     .double 0.83333333333333337     /* 5.0 / 6.0 */
.LCabs:     .quad 0x7fffffffffffffff        /* |x| mask (xmm), twice for 16B */
            .quad 0x7fffffffffffffff
