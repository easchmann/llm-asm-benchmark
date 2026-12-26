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
    subq    $48, %rsp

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
    movsd   (%r13, %rax, 8), %xmm0   /* xmm0 = flat[i] */
    movsd   %xmm0, 24(%rsp)          /* keep a copy in memory for later */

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

    /* store s0..s4 into stack scratch slots for safe reuse */
    movsd   -112(%r9, %rax), %xmm0   /* s0 */
    movsd   %xmm0, 32(%rsp)
    movsd   -56(%r9, %rax), %xmm0    /* s1 */
    movsd   %xmm0, 40(%rsp)
    /* we need more scratch; extend stack usage via local temp area below rsp is not safe,
       so instead keep s2,s3,s4 in registers that we don't clobber: xmm2,xmm3,xmm4 */
    movsd   0(%r9, %rax), %xmm2      /* s2 */
    movsd   56(%r9, %rax), %xmm3     /* s3 */
    movsd   112(%r9, %rax), %xmm4    /* s4 */

    movsd   32(%rsp), %xmm0          /* s0 */
    movsd   40(%rsp), %xmm1          /* s1 */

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
    andpd   %xmm13, %xmm12   /* abs -> tau */

    /* c1 = 1 + tau/(b1+eps), c2 = 1+tau/(b2+eps), c3 = 1+tau/(b3+eps) */
    movsd   .Leps(%rip), %xmm13
    movsd   .Lone(%rip), %xmm14

    movsd   %xmm5, %xmm6     /* b1 (xmm6 no longer needed as 13/12) */
    addsd   %xmm13, %xmm6
    movsd   %xmm12, %xmm15
    divsd   %xmm6, %xmm15
    addsd   %xmm14, %xmm15    /* c1 -> store */
    movsd   %xmm15, 16(%rsp)  /* c1 temp save */

    movsd   %xmm9, %xmm6     /* b2 */
    addsd   %xmm13, %xmm6
    movsd   %xmm12, %xmm15
    divsd   %xmm6, %xmm15
    addsd   %xmm14, %xmm15    /* c2 */
    movsd   %xmm15, %xmm8     /* keep c2 in xmm8 (1/4 const no longer needed) */

    movsd   %xmm11, %xmm6    /* b3 */
    addsd   %xmm13, %xmm6
    movsd   %xmm12, %xmm15
    divsd   %xmm6, %xmm15
    addsd   %xmm14, %xmm15    /* c3 */
    movsd   %xmm15, %xmm6     /* keep c3 in xmm6 */

    movsd   16(%rsp), %xmm1   /* c1 -> xmm1 (reusing xmm1, s1 no longer needed) */
    /* now: xmm1=c1, xmm8=c2, xmm6=c3 */
    /* xmm0=s0, xmm2=s2, xmm3=s3, xmm4=s4 still valid; s1 was in old xmm1, now lost but saved below */
    movsd   40(%rsp), %xmm5   /* reload s1 into xmm5 */

    /* Now registers: xmm0=s0, xmm5=s1, xmm2=s2, xmm3=s3, xmm4=s4,
       xmm1=c1, xmm8=c2, xmm6=c3 */

    /* right-face candidates:
       r1 = (2*s0 -7*s1+11*s2)/6
       r2 = (-s1+5*s2+2*s3)/6
       r3 = (2*s2+5*s3-s4)/6
    */
    movsd   .Lc1_6(%rip), %xmm10    /* 1/6 constant */

    movsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm9            /* 2*s0 */
    movsd   .Lc7(%rip), %xmm13
    movsd   %xmm5, %xmm14
    mulsd   %xmm13, %xmm14          /* 7*s1 */
    subsd   %xmm14, %xmm9
    movsd   .Lc11(%rip), %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm14          /* 11*s2 */
    addsd   %xmm14, %xmm9
    mulsd   %xmm10, %xmm9           /* r1 */
    movsd   %xmm9, 16(%rsp)         /* save r1 */

    movsd   .Lc5(%rip), %xmm12
    movsd   %xmm2, %xmm13
    mulsd   %xmm12, %xmm13          /* 5*s2 */
    movsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm14          /* 2*s3 */
    movsd   %xmm5, %xmm11
    xorpd   .Lnegmask(%rip), %xmm11 /* -s1 */
    addsd   %xmm13, %xmm11
    addsd   %xmm14, %xmm11
    mulsd   %xmm10, %xmm11           /* r2 */

    movsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm12           /* 2*s2 */
    movsd   %xmm3, %xmm13
    movsd   .Lc5(%rip), %xmm14
    mulsd   %xmm14, %xmm13           /* 5*s3 */
    addsd   %xmm13, %xmm12
    subsd   %xmm4, %xmm12            /* 2s2+5s3-s4 */
    mulsd   %xmm10, %xmm12           /* r3 */

    movsd   16(%rsp), %xmm9          /* r1 */

    /* weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 ; normalize */
    movsd   .Lc01(%rip), %xmm13
    mulsd   %xmm1, %xmm13           /* w1 */
    movsd   .Lc06(%rip), %xmm14
    mulsd   %xmm8, %xmm14           /* w2 */
    movsd   .Lc03(%rip), %xmm15
    mulsd   %xmm6, %xmm15           /* w3 */

    movsd   %xmm13, %xmm7
    addsd   %xmm14, %xmm7
    addsd   %xmm15, %xmm7            /* sum */
    movsd   .Lone(%rip), %xmm9       /* reuse xmm9 after r1 consumed below */
    /* need r1 preserved: multiply first before destroying */
    mulsd   16(%rsp), %xmm13         /* w1*r1 using memory operand */
    divsd   %xmm7, %xmm9             /* actually recompute properly below */

    /* Simpler: recompute normalized weights explicitly */
    movsd   .Lone(%rip), %xmm9
    movsd   %xmm13, %xmm7            /* w1*r1 already (oops, xmm13 overwritten) */

    /* --- restart right-face combination cleanly --- */
    /* recompute w1,w2,w3 fresh (unnormalized) */
    movsd   .Lc01(%rip), %xmm13
    mulsd   %xmm1, %xmm13            /* w1 */
    movsd   .Lc06(%rip), %xmm14
    mulsd   %xmm8, %xmm14            /* w2 */
    movsd   .Lc03(%rip), %xmm15
    mulsd   %xmm6, %xmm15            /* w3 */

    movsd   %xmm13, %xmm7
    addsd   %xmm14, %xmm7
    addsd   %xmm15, %xmm7            /* sum */
    movsd   .Lone(%rip), %xmm9
    divsd   %xmm7, %xmm9             /* 1/sum */

    mulsd   %xmm9, %xmm13            /* norm w1 */
    mulsd   %xmm9, %xmm14            /* norm w2 */
    mulsd   %xmm9, %xmm15            /* norm w3 */

    movsd   16(%rsp), %xmm7          /* r1 reload */
    mulsd   %xmm13, %xmm7            /* w1*r1 */
    movsd   %xmm11, %xmm12_save_placeholder_unused /* no-op placeholder removed below */

    .skip 0

    /* compute right = w1*r1 + w2*r2 + w3*r3 */
    movsd   16(%rsp), %xmm9          /* r1 */
    mulsd   %xmm13, %xmm9
    movsd   %xmm11, %xmm10           /* r2 copy */
    mulsd   %xmm14, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm12, %xmm10           /* r3 copy */
    mulsd   %xmm15, %xmm10
    addsd   %xmm10, %xmm9            /* right in xmm9 */

    movsd   %xmm9, 16(%rsp)          /* save right */

    /* --- left face ---
       l1 = (-s0+5*s1+2*s2)/6
       l2 = (2*s1+5*s2-s3)/6
       l3 = (11*s2-7*s3+2*s4)/6
       weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
    */
    movsd   .Lc1_6(%rip), %xmm10

    movsd   %xmm0, %xmm9
    xorpd   .Lnegmask(%rip), %xmm9   /* -s0 */
    movsd   .Lc5(%rip), %xmm13
    movsd   %xmm5, %xmm14
    mulsd   %xmm13, %xmm14           /* 5*s1 */
    addsd   %xmm14, %xmm9
    movsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm14           /* 2*s2 */
    addsd   %xmm14, %xmm9            /* -s0+5s1+2s2 */
    mulsd   %xmm10, %xmm9            /* l1 */

    movsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm11           /* 2*s1 */
    movsd   .Lc5(%rip), %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm14           /* 5*s2 */
    addsd   %xmm14, %xmm11
    subsd   %xmm3, %xmm11            /* 2s1+5s2-s3 */
    mulsd   %xmm10, %xmm11           /* l2 */

    movsd   .Lc11(%rip), %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm14           /* 11*s2 */
    movsd   .Lc7(%rip), %xmm15
    movsd   %xmm3, %xmm12
    mulsd   %xmm15, %xmm12           /* 7*s3 */
    subsd   %xmm12, %xmm14
    movsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm12           /* 2*s4 */
    addsd   %xmm12, %xmm14           /* 11s2-7s3+2s4 */
    mulsd   %xmm10, %xmm14           /* l3 */

    /* weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd   .Lc03(%rip), %xmm13
    mulsd   %xmm1, %xmm13            /* w1 */
    movsd   .Lc06(%rip), %xmm15
    mulsd   %xmm8, %xmm15            /* w2 */
    movsd   .Lc01(%rip), %xmm12
    mulsd   %xmm6, %xmm12            /* w3 */

    movsd   %xmm13, %xmm7
    addsd   %xmm15, %xmm7
    addsd   %xmm12, %xmm7             /* sum */
    movsd   .Lone(%rip), %xmm10
    divsd   %xmm7, %xmm10             /* 1/sum */

    mulsd   %xmm10, %xmm13            /* norm w1 */
    mulsd   %xmm10, %xmm15            /* norm w2 */
    mulsd   %xmm10, %xmm12            /* norm w3 */

    mulsd   %xmm13, %xmm9             /* w1*l1 */
    mulsd   %xmm15, %xmm11            /* w2*l2 */
    mulsd   %xmm12, %xmm14            /* w3*l3 */
    addsd   %xmm11, %xmm9
    addsd   %xmm14, %xmm9              /* left in xmm9 */

    /* reload right from temp, s2 still in xmm2 */
    movsd   16(%rsp), %xmm10          /* right */

    /* mix: face = flat*face + (1-flat)*s2 */
    movsd   24(%rsp), %xmm0           /* flat[i] */
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1              /* 1-flat */

    movsd   %xmm10, %xmm13
    mulsd   %xmm0, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm13             /* mixed right */

    movsd   %xmm9, %xmm15
    mulsd   %xmm0, %xmm15
    movsd   %xmm2, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm15               /* mixed left */

    /* condition: (right-s2)*(s2-left) <= 0 => both = s2 */
    movsd   %xmm13, %xmm11
    subsd   %xmm2, %xmm11               /* right-s2 */
    movsd   %xmm2, %xmm12
    subsd   %xmm15, %xmm12              /* s2-left */
    mulsd   %xmm12, %xmm11               /* product */

    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm11
    ja      .Lkeep_faces
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm15
.Lkeep_faces:

    /* store results: qp[v] = right (xmm13), qm[v] = left (xmm15) */
    movsd   %xmm15, (%r10, %rax)
    movsd   %xmm13, (%r11, %rax)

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
    addq    $48, %rsp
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
