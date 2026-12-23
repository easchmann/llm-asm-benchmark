/* spark_weno: WENO5 reconstruction, x86-64 SSE2 */
    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    /* args:
       rdi = n
       rsi = q
       rdx = flat
       xmm0 = smalldens
       xmm1 = smallpres
       rcx = qm
       r8  = qp
    */
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* save smalldens/smallpres on stack */
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    movsd   %xmm1, 8(%rsp)

    xorq    %r9, %r9          /* i = 0 */

.Lloop_i:
    cmpq    %rdi, %r9
    jge     .Lend_loop

    /* f = flat[i] */
    movsd   (%rdx,%r9,8), %xmm15      /* xmm15 = f */
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14            /* xmm14 = 1-f */

    /* base index for cell i-2 in q: (i-2+2)=i -> element index i*7 */
    movq    %r9, %r10
    imulq   $7, %r10, %r10            /* r10 = i*7 : offset for s0 row (cell i-2) */

    leaq    (%rsi,%r10,8), %r11       /* r11 = &q[7*i]  (s0 base) */
    movq    %r11, %rax
    addq    $56, %rax                 /* s1 base = s0base + 7*8 */
    movq    %rax, %r12
    addq    $56, %r12                 /* s2 base */
    movq    %r12, %r13
    addq    $56, %r13                 /* s3 base */
    movq    %r13, %r14
    addq    $56, %r14                 /* s4 base */

    /* output bases */
    movq    %r9, %rax
    imulq   $56, %rax, %rax           /* i*7*8 */
    leaq    (%r8,%rax), %r15          /* qp base for this i */
    leaq    (%rcx,%rax), %rbx         /* qm base for this i */

    xorl    %eax, %eax                /* v = 0 */

.Lloop_v:
    cmpl    $7, %eax
    jge     .Lend_v

    movsd   (%r11,%rax,8), %xmm0      /* s0 */
    movsd   (%r12,%rax,8), %xmm1      /* s1 */
    movsd   (%r13,%rax,8), %xmm2      /* s2 */
    movsd   (%r14,%rax,8), %xmm3      /* s3 base is r14 - wait fix below */

    /* fix: s3 base is r13+56 bytes = r14's original purpose; recompute correctly */
    movsd   56(%r13,%rax,8), %xmm3    /* s3 = s2base + 56 bytes */
    movsd   56(%r14,%rax,8), %xmm4    /* s4 = s4base_wrong; fix below */

    /* Correct bases recap:
       r11 = s0 base, r12 = s1 base, r13 = s2 base, r14 = s3 base? No:
       r11=s0base, r12=s1base=r11+56, r13=s2base=r12+56, r14=s4base=r13+56+56
       Actually r14 was set as r13+56, so r14 = s3 base, and s4 base = r14+56.
    */
    movsd   (%r14,%rax,8), %xmm3      /* s3 = r14 base (correct: r14 = s2base+56 = s3base) */
    movsd   56(%r14,%rax,8), %xmm4    /* s4 = s3base + 56 */

    /* b1: t = s0 -2*s1 + s2; u = s0 -4*s1 +3*s2 */
    movsd   %xmm0, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5              /* xmm5 = t1 */
    movsd   %xmm0, %xmm7
    movsd   .Lfour(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm7
    movsd   .Lthree(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7               /* xmm7 = u1 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm7, %xmm7
    movsd   .Lc1312(%rip), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   .Lquarter(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm11              /* b1 */

    /* b2: t = s1 -2*s2 + s3; u = s1 - s3 */
    movsd   %xmm1, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5               /* t2 */
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7               /* u2 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm7, %xmm7
    movsd   .Lc1312(%rip), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   .Lquarter(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm12              /* b2 */

    /* b3: t = s2 -2*s3 + s4; u = 3*s2 -4*s3 + s4 */
    movsd   %xmm2, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5               /* t3 */
    movsd   .Lthree(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    movsd   .Lfour(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7               /* u3 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm7, %xmm7
    movsd   .Lc1312(%rip), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   .Lquarter(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm13              /* b3 */

    /* tau = |b1-b3| */
    movsd   %xmm11, %xmm9
    subsd   %xmm13, %xmm9
    movsd   .Labsmask(%rip), %xmm10
    andpd   %xmm10, %xmm9              /* tau */

    movsd   .Ltiny(%rip), %xmm10       /* 1e-36 */

    /* b1 = 1 + tau/(b1+tiny) */
    movsd   %xmm11, %xmm5
    addsd   %xmm10, %xmm5
    movsd   %xmm9, %xmm6
    divsd   %xmm5, %xmm6
    movsd   .Lone(%rip), %xmm5
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm11              /* b1 final */

    movsd   %xmm12, %xmm5
    addsd   %xmm10, %xmm5
    movsd   %xmm9, %xmm6
    divsd   %xmm5, %xmm6
    movsd   .Lone(%rip), %xmm5
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm12              /* b2 final */

    movsd   %xmm13, %xmm5
    addsd   %xmm10, %xmm5
    movsd   %xmm9, %xmm6
    divsd   %xmm5, %xmm6
    movsd   .Lone(%rip), %xmm5
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm13              /* b3 final */

    /* ---- up ---- */
    movsd   .Lw01(%rip), %xmm5         /* 0.1 */
    mulsd   %xmm11, %xmm5              /* a1 */
    movsd   .Lw06(%rip), %xmm6
    mulsd   %xmm12, %xmm6              /* a2 */
    movsd   .Lw03(%rip), %xmm7
    mulsd   %xmm13, %xmm7              /* a3 */

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   .Lone(%rip), %xmm9
    divsd   %xmm8, %xmm9               /* inv */

    /* poly1 = 2/6*s0 -7/6*s1 + 11/6*s2 */
    movsd   .Lc2_6(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    movsd   .Lcm7_6(%rip), %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm10, %xmm8
    movsd   .Lc11_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm8               /* poly1 */
    mulsd   %xmm9, %xmm5                /* inv*a1 */
    mulsd   %xmm8, %xmm5                /* term1 */

    /* poly2 = -1/6*s1 +5/6*s2 +2/6*s3 */
    movsd   .Lcm1_6(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    movsd   .Lc5_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm8
    movsd   .Lc2_6(%rip), %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm8                /* poly2 */
    mulsd   %xmm9, %xmm6                 /* inv*a2 */
    mulsd   %xmm8, %xmm6                 /* term2 */

    /* poly3 = 2/6*s2 +5/6*s3 -1/6*s4 */
    movsd   .Lc2_6(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   .Lc5_6(%rip), %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm8
    movsd   .Lcm1_6(%rip), %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm8                 /* poly3 */
    mulsd   %xmm9, %xmm7                  /* inv*a3 */
    mulsd   %xmm8, %xmm7                  /* term3 */

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5                  /* up raw in xmm5 */

    movsd   %xmm15, %xmm8                 /* f */
    mulsd   %xmm5, %xmm8                  /* f*up */
    movsd   %xmm14, %xmm10                /* 1-f */
    mulsd   %xmm2, %xmm10                 /* (1-f)*s2 */
    addsd   %xmm10, %xmm8
    movsd   %xmm8, %xmm5                  /* up final -> xmm5 */

    /* ---- um ---- */
    movsd   .Lw03(%rip), %xmm6          /* 0.3 */
    mulsd   %xmm11, %xmm6               /* a1 */
    movsd   .Lw06(%rip), %xmm7
    mulsd   %xmm12, %xmm7               /* a2 */
    movsd   .Lw01(%rip), %xmm8
    mulsd   %xmm13, %xmm8               /* a3 */

    movsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    movsd   .Lone(%rip), %xmm10
    divsd   %xmm9, %xmm10               /* inv */

    /* poly1m = -1/6*s0 +5/6*s1 +2/6*s2 */
    movsd   .Lcm1_6(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   .Lc5_6(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm9
    movsd   .Lc2_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm9                /* poly1m */
    mulsd   %xmm10, %xmm6                /* inv*a1 */
    mulsd   %xmm9, %xmm6                 /* term1m */

    /* poly2m = 2/6*s1 +5/6*s2 -1/6*s3 */
    movsd   .Lc2_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   .Lc5_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm9
    movsd   .Lcm1_6(%rip), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm9                 /* poly2m */
    mulsd   %xmm10, %xmm7                 /* inv*a2 */
    mulsd   %xmm9, %xmm7                  /* term2m */

    /* poly3m = 11/6*s2 -7/6*s3 +2/6*s4 */
    movsd   .Lc11_6(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   .Lcm7_6(%rip), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm9
    movsd   .Lc2_6(%rip), %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm9                  /* poly3m */
    mulsd   %xmm10, %xmm8                  /* inv*a3 */
    mulsd   %xmm9, %xmm8                   /* term3m */

    addsd   %xmm7, %xmm6
    addsd   %xmm8, %xmm6                   /* um raw in xmm6 */

    movsd   %xmm15, %xmm9
    mulsd   %xmm6, %xmm9                   /* f*um */
    movsd   %xmm14, %xmm10
    mulsd   %xmm2, %xmm10                  /* (1-f)*s2 */
    addsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm6                   /* um final -> xmm6 */

    /* condition: (up-s2)*(s2-um) <= 0 -> set both = s2 */
    movsd   %xmm5, %xmm9
    subsd   %xmm2, %xmm9                   /* up - s2 */
    movsd   %xmm2, %xmm10
    subsd   %xmm6, %xmm10                  /* s2 - um */
    mulsd   %xmm10, %xmm9                  /* product */

    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm9
    ja      .Lkeep                         /* product > 0 -> keep */
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
.Lkeep:

    movsd   %xmm5, (%r15,%rax,8)
    movsd   %xmm6, (%rbx,%rax,8)

    incl    %eax
    jmp     .Lloop_v

.Lend_v:
    /* clamp density/pressure */
    movsd   16(%rsp), %xmm0        /* smalldens */
    movsd   24(%rsp), %xmm1       /* smallpres */

    movsd   (%r15), %xmm2        /* qp DENS */
    comisd  %xmm2, %xmm0
    jbe     1f
    movsd   %xmm0, (%r15)
1:
    movsd   32(%r15), %xmm2      /* qp PRES (index4*8=32) */
    comisd  %xmm2, %xmm1
    jbe     2f
    movsd   %xmm1, 32(%r15)
2:
    movsd   (%rbx), %xmm2        /* qm DENS */
    comisd  %xmm2, %xmm0
    jbe     3f
    movsd   %xmm0, (%rbx)
3:
    movsd   32(%rbx), %xmm2      /* qm PRES */
    comisd  %xmm2, %xmm1
    jbe     4f
    movsd   %xmm1, 32(%rbx)
4:

    incq    %r9
    jmp     .Lloop_i

.Lend_loop:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.Lone:      .double 1.0
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lquarter:  .double 0.25
.Lc1312:    .double 1.0833333333333333333   /* 13/12 */
.Ltiny:     .double 1e-36
.Lw01:      .double 0.1
.Lw03:      .double 0.3
.Lw06:      .double 0.6
.Lc2_6:     .double 0.33333333333333333333   /* 2/6 */
.Lcm7_6:    .double -1.1666666666666666667   /* -7/6 */
.Lc11_6:    .double 1.8333333333333333333    /* 11/6 */
.Lcm1_6:    .double -0.16666666666666666667  /* -1/6 */
.Lc5_6:     .double 0.83333333333333333333   /* 5/6 */
    .align 16
.Labsmask:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
