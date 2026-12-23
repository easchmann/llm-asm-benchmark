/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV ABI:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .text
    .globl spark_weno
    .type spark_weno,@function

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $40, %rsp

    /* save smalldens/smallpres on stack */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    movq    %rdi, %rbx      /* n */
    movq    %rsi, %r12      /* q */
    movq    %rdx, %r13      /* flat */
    movq    %rcx, %r14      /* qm */
    movq    %r8,  %r15      /* qp */

    xorq    %rbp, %rbp      /* i = 0 */

.Lloop_i:
    cmpq    %rbx, %rbp
    jge     .Lend_loop

    /* base pointer for cell i in q: q + 7*(i+2)*8 */
    movq    %rbp, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    leaq    (%r12, %rax), %r9   /* r9 = &q[cell i] (this is s2 base) */

    /* flat[i] */
    movq    %rbp, %rax
    movsd   (%r13, %rax, 8), %xmm15   /* xmm15 = flat[i] */
    movsd   %xmm15, 24(%rsp)          /* keep a copy in memory for later */

    /* qm/qp base for this cell */
    movq    %rbp, %rax
    imulq   $56, %rax, %rax
    leaq    (%r14, %rax), %r10   /* qm cell base */
    leaq    (%r15, %rax), %r11   /* qp cell base */

    xorq    %rcx, %rcx      /* v = 0 .. 6 */

.Lloop_v:
    cmpq    $7, %rcx
    jge     .Lend_v

    /* load s0..s4 for variable v */
    movq    %rcx, %rax
    imulq   $8, %rax, %rax     /* v*8 */

    movsd   -112(%r9, %rax), %xmm0   /* s0 */
    movsd   -56(%r9, %rax), %xmm1    /* s1 */
    movsd   0(%r9, %rax), %xmm2      /* s2 */
    movsd   56(%r9, %rax), %xmm3     /* s3 */
    movsd   112(%r9, %rax), %xmm4    /* s4 */

    /* compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5     /* xmm5 = s0-2s1+s2 */
    mulsd   %xmm5, %xmm5     /* squared */
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5     /* 13/12 * t1^2 */

    movsd   %xmm0, %xmm7
    movsd   .Lc4(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm7
    movsd   .Lc3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7      /* xmm7 = s0-4s1+3s2 */
    mulsd   %xmm7, %xmm7
    movsd   .Lc1_4(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5      /* b1 in xmm5 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm9
    subsd   %xmm2, %xmm9
    subsd   %xmm2, %xmm9
    addsd   %xmm3, %xmm9     /* s1-2s2+s3 */
    mulsd   %xmm9, %xmm9
    mulsd   %xmm6, %xmm9     /* 13/12 * ... */

    movsd   %xmm1, %xmm10
    subsd   %xmm3, %xmm10    /* s1-s3 */
    mulsd   %xmm10, %xmm10
    mulsd   %xmm8, %xmm10    /* 1/4 * ... (xmm8 still has 1/4) */
    addsd   %xmm10, %xmm9    /* b2 in xmm9 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   %xmm2, %xmm11
    subsd   %xmm3, %xmm11
    subsd   %xmm3, %xmm11
    addsd   %xmm4, %xmm11    /* s2-2s3+s4 */
    mulsd   %xmm11, %xmm11
    mulsd   %xmm6, %xmm11

    movsd   .Lc3(%rip), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   .Lc4(%rip), %xmm13
    mulsd   %xmm3, %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm4, %xmm12   /* 3s2-4s3+s4 */
    mulsd   %xmm12, %xmm12
    mulsd   %xmm8, %xmm12   /* 1/4 * ... */
    addsd   %xmm12, %xmm11  /* b3 in xmm11 */

    /* tau = |b1-b3| */
    movsd   %xmm5, %xmm12
    subsd   %xmm11, %xmm12
    movsd   .Lcabs(%rip), %xmm13
    andpd   %xmm13, %xmm12   /* abs */

    /* c1 = 1 + tau/(b1+eps), c2 = 1+tau/(b2+eps), c3 = 1+tau/(b3+eps) */
    movsd   .Leps(%rip), %xmm13
    movsd   .Lone(%rip), %xmm14

    movsd   %xmm5, %xmm0     /* b1 */
    addsd   %xmm13, %xmm0
    movsd   %xmm12, %xmm1    /* tau */
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1    /* c1 in xmm1 */

    movsd   %xmm9, %xmm2     /* b2 */
    addsd   %xmm13, %xmm2
    movsd   %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   %xmm14, %xmm3    /* c2 in xmm3 */

    movsd   %xmm11, %xmm4    /* b3 */
    addsd   %xmm13, %xmm4
    movsd   %xmm12, %xmm6
    divsd   %xmm4, %xmm6
    addsd   %xmm14, %xmm6    /* c3 in xmm6 */

    /* now reload s0..s4 (xmm0..xmm4 were reused) */
    movsd   -112(%r9, %rax), %xmm0   /* s0 */
    movsd   -56(%r9, %rax), %xmm2    /* s1 */
    movsd   0(%r9, %rax), %xmm4      /* s2 */
    movsd   56(%r9, %rax), %xmm5     /* s3 */
    movsd   112(%r9, %rax), %xmm7    /* s4 */
    /* xmm1=c1, xmm3=c2, xmm6=c3 preserved */

    /* right-face candidates:
       r1 = (2*s0 -7*s1+11*s2)/6
       r2 = (-s1+5*s2+2*s3)/6
       r3 = (2*s2+5*s3-s4)/6
    */
    movsd   .Lc1_6(%rip), %xmm10    /* 1/6 constant, kept in xmm10 */

    movsd   .Lc2(%rip), %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9          /* 2*s0 */
    movsd   .Lc7(%rip), %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm14        /* 7*s1 */
    subsd   %xmm14, %xmm9
    movsd   .Lc11(%rip), %xmm13
    movsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm14        /* 11*s2 */
    addsd   %xmm14, %xmm9
    mulsd   %xmm10, %xmm9          /* r1 in xmm9 */

    /* r2 = -s1 + 5*s2 + 2*s3, all /6 */
    movsd   .Lc5(%rip), %xmm12
    movsd   %xmm4, %xmm13
    mulsd   %xmm12, %xmm13        /* 5*s2 */
    movsd   %xmm5, %xmm14
    addsd   %xmm14, %xmm14        /* 2*s3 */

    movsd   %xmm2, %xmm11
    xorpd   .Lnegmask(%rip), %xmm11  /* -s1 */
    addsd   %xmm13, %xmm11           /* -s1+5*s2 */
    addsd   %xmm14, %xmm11           /* -s1+5*s2+2*s3 */
    mulsd   %xmm10, %xmm11            /* r2 in xmm11, /6 */

    /* r3 = (2*s2+5*s3-s4)/6 */
    movsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm12         /* 2*s2 */
    movsd   %xmm5, %xmm13
    movsd   .Lc5(%rip), %xmm14
    mulsd   %xmm14, %xmm13         /* 5*s3 */
    addsd   %xmm13, %xmm12
    subsd   %xmm7, %xmm12          /* 2s2+5s3-s4 */
    mulsd   %xmm10, %xmm12          /* r3 in xmm12, /6 */

    /* weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 ; normalize */
    movsd   .Lc01(%rip), %xmm13
    mulsd   %xmm1, %xmm13           /* w1 */
    movsd   .Lc06(%rip), %xmm14
    mulsd   %xmm3, %xmm14           /* w2 */
    movsd   .Lc03(%rip), %xmm15
    mulsd   %xmm6, %xmm15           /* w3 */

    movsd   %xmm13, %xmm0
    addsd   %xmm14, %xmm0
    addsd   %xmm15, %xmm0            /* sum */
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2             /* 1/sum */

    mulsd   %xmm2, %xmm13            /* norm w1 */
    mulsd   %xmm2, %xmm14            /* norm w2 */
    mulsd   %xmm2, %xmm15            /* norm w3 */

    /* right face value = w1*r1 + w2*r2 + w3*r3 */
    mulsd   %xmm13, %xmm9
    mulsd   %xmm14, %xmm11
    mulsd   %xmm15, %xmm12
    addsd   %xmm11, %xmm9
    addsd   %xmm12, %xmm9           /* right in xmm9 */

    /* save right to a temp stack slot */
    movsd   %xmm9, 16(%rsp)

    /* --- left face ---
       l1 = (-s0+5*s1+2*s2)/6
       l2 = (2*s1+5*s2-s3)/6
       l3 = (11*s2-7*s3+2*s4)/6
       weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
    */
    movsd   %xmm0, %xmm9             /* s0 */
    xorpd   .Lnegmask(%rip), %xmm9   /* -s0 */
    movsd   .Lc5(%rip), %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm14           /* 5*s1 */
    addsd   %xmm14, %xmm9
    movsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm14           /* 2*s2 */
    addsd   %xmm14, %xmm9             /* -s0+5s1+2s2 */
    mulsd   %xmm10, %xmm9             /* l1 */

    movsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm11            /* 2*s1 */
    movsd   .Lc5(%rip), %xmm13
    movsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm14            /* 5*s2 */
    addsd   %xmm14, %xmm11
    subsd   %xmm5, %xmm11             /* 2s1+5s2-s3 */
    mulsd   %xmm10, %xmm11            /* l2 */

    movsd   .Lc11(%rip), %xmm13
    movsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm14            /* 11*s2 */
    movsd   .Lc7(%rip), %xmm15
    movsd   %xmm5, %xmm0
    mulsd   %xmm15, %xmm0             /* 7*s3 */
    subsd   %xmm0, %xmm14
    movsd   %xmm7, %xmm0
    addsd   %xmm0, %xmm0               /* 2*s4 */
    addsd   %xmm0, %xmm14              /* 11s2-7s3+2s4 */
    mulsd   %xmm10, %xmm14             /* l3 (in xmm14) */
    movsd   %xmm14, %xmm13             /* l3 -> xmm13 */

    movsd   .Lc03(%rip), %xmm0
    mulsd   %xmm1, %xmm0              /* w1 = 0.3*c1 */
    movsd   .Lc06(%rip), %xmm14
    mulsd   %xmm3, %xmm14              /* w2 = 0.6*c2 */
    movsd   .Lc01(%rip), %xmm15
    mulsd   %xmm6, %xmm15              /* w3 = 0.1*c3 */

    movsd   %xmm0, %xmm2
    addsd   %xmm14, %xmm2
    addsd   %xmm15, %xmm2
    movsd   .Lone(%rip), %xmm4
    divsd   %xmm2, %xmm4

    mulsd   %xmm4, %xmm0
    mulsd   %xmm4, %xmm14
    mulsd   %xmm4, %xmm15

    mulsd   %xmm0, %xmm9
    mulsd   %xmm14, %xmm11
    mulsd   %xmm15, %xmm13
    addsd   %xmm11, %xmm9
    addsd   %xmm13, %xmm9             /* left in xmm9 */

    /* reload right from temp, s2 from memory */
    movsd   16(%rsp), %xmm10          /* right */
    movsd   0(%r9, %rax), %xmm4       /* s2 */

    /* mix: face = flat*face + (1-flat)*s2 */
    movsd   24(%rsp), %xmm0           /* flat[i] */
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1              /* 1-flat */

    movsd   %xmm10, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm4, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2              /* mixed right */

    movsd   %xmm9, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5              /* mixed left */

    /* condition: (right-s2)*(s2-left) <= 0 => both = s2 */
    movsd   %xmm2, %xmm7
    subsd   %xmm4, %xmm7              /* right-s2 */
    movsd   %xmm4, %xmm8
    subsd   %xmm5, %xmm8              /* s2-left */
    mulsd   %xmm8, %xmm7              /* product */

    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm7
    ja      .Lkeep_faces
    /* set both to s2 */
    movsd   %xmm4, %xmm2
    movsd   %xmm4, %xmm5
.Lkeep_faces:

    /* store results: qp[v] = right (xmm2), qm[v] = left (xmm5) */
    movsd   %xmm5, (%r10, %rax)
    movsd   %xmm2, (%r11, %rax)

    incq    %rcx
    jmp     .Lloop_v

.Lend_v:
    /* clamp density (v=0) and pressure (v=4) to smalldens/smallpres */
    movsd   0(%rsp), %xmm0           /* smalldens */
    movsd   8(%rsp), %xmm1           /* smallpres */

    movsd   0(%r10), %xmm2           /* qm density */
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%r10)
    movsd   0(%r11), %xmm3           /* qp density */
    maxsd   %xmm0, %xmm3
    movsd   %xmm3, 0(%r11)

    movsd   32(%r10), %xmm4          /* qm pressure, v=4 -> offset 32 */
    maxsd   %xmm1, %xmm4
    movsd   %xmm4, 32(%r10)
    movsd   32(%r11), %xmm5
    maxsd   %xmm1, %xmm5
    movsd   %xmm5, 32(%r11)

    incq    %rbp
    jmp     .Lloop_i

.Lend_loop:
    addq    $40, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Lc13_12: .double 1.0833333333333333
.Lc1_4:   .double 0.25
.Lc4:     .double 4.0
.Lc3:     .double 3.0
.Lc5:     .double 5.0
.Lc7:     .double 7.0
.Lc11:    .double 11.0
.Lc2:     .double 2.0
.Lc1_6:   .double 0.16666666666666666
.Lc01:    .double 0.1
.Lc06:    .double 0.6
.Lc03:    .double 0.3
.Leps:    .double 1e-36
.Lone:    .double 1.0
.align 16
.Lcabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 16
.Lnegmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
