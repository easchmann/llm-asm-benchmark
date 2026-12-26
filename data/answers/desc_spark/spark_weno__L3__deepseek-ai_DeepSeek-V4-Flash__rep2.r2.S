/* spark_weno.S */
.globl spark_weno
.text

/* void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp) */
spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $224, %rsp          /* 28 doubles for scratch */

    movq    %rdi, %r15          /* n */
    movq    %rsi, %rbx          /* q */
    movq    %rdx, %r14          /* flat */
    movsd   %xmm0, 8(%rsp)      /* smalldens */
    movsd   %xmm1, 16(%rsp)     /* smallpres */
    movq    %rcx, %r12          /* qm */
    movq    %r8,  %r13          /* qp */

    xorl    %r10d, %r10d        /* i = 0 */

.Lloop:
    cmpq    %r15, %r10
    jge     .Ldone

    /* base_q = q + 7*(i+2) */
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    addq    $14, %rax           /* 7*(i+2) */
    shlq    $3, %rax            /* byte offset */
    addq    %rbx, %rax
    movq    %rax, 24(%rsp)      /* base_q */

    /* flat[i] */
    movsd   (%r14,%r10,8), %xmm8
    movsd   %xmm8, 32(%rsp)

    /* process 7 variables */
    xorl    %r11d, %r11d        /* v = 0 */
.Lvar:
    cmpl    $7, %r11d
    jge     .Lnextcell

    /* load s0..s4 */
    movq    24(%rsp), %rax
    movl    %r11d, %ecx
    imulq   $8, %rcx, %rcx      /* variable byte offset */

    movsd   -112(%rax,%rcx), %xmm1    /* s0 */
    movsd   -56(%rax,%rcx),  %xmm2    /* s1 */
    movsd   0(%rax,%rcx),    %xmm3    /* s2 */
    movsd   56(%rax,%rcx),   %xmm4    /* s3 */
    movsd   112(%rax,%rcx),  %xmm5    /* s4 */

    /* store s0..s4 */
    movsd   %xmm1, 40(%rsp)
    movsd   %xmm2, 48(%rsp)
    movsd   %xmm3, 56(%rsp)
    movsd   %xmm4, 64(%rsp)
    movsd   %xmm5, 72(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm0
    subsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .L13_12(%rip), %xmm0
    movsd   %xmm0, 80(%rsp)

    movsd   %xmm1, %xmm0
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm0, %xmm6
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm0
    subsd   %xmm6, %xmm0   /* s0-4*s1+3*s2 */
    mulsd   %xmm0, %xmm0
    mulsd   .L1_4(%rip), %xmm0
    addsd   80(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)   /* b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm2, %xmm0
    addsd   %xmm2, %xmm0
    subsd   %xmm3, %xmm0
    subsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .L13_12(%rip), %xmm0
    movsd   %xmm0, 88(%rsp)

    movsd   %xmm2, %xmm0
    subsd   %xmm4, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .L1_4(%rip), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 88(%rsp)   /* b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd   %xmm3, %xmm0
    addsd   %xmm3, %xmm0
    subsd   %xmm4, %xmm0
    subsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .L13_12(%rip), %xmm0
    movsd   %xmm0, 96(%rsp)

    movsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm4, %xmm0
    subsd   %xmm4, %xmm0
    subsd   %xmm4, %xmm0
    subsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .L1_4(%rip), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 96(%rsp)   /* b3 */

    /* tau = |b1-b3| */
    movsd   80(%rsp), %xmm0
    subsd   96(%rsp), %xmm0
    andpd   .L_abs_mask(%rip), %xmm0
    movsd   %xmm0, 104(%rsp)

    /* c1..c3 = 1 + tau/(bk+1e-36) */
    movsd   .L_eps(%rip), %xmm1

    movsd   80(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   104(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    addsd   .L_one(%rip), %xmm2
    movsd   %xmm2, 112(%rsp)   /* c1 */

    movsd   88(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   104(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    addsd   .L_one(%rip), %xmm2
    movsd   %xmm2, 120(%rsp)   /* c2 */

    movsd   96(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   104(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    addsd   .L_one(%rip), %xmm2
    movsd   %xmm2, 128(%rsp)   /* c3 */

    /* right candidates */
    /* r1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   40(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   .L_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   .L_11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 136(%rsp)

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   48(%rsp), %xmm0
    xorpd   %xmm0, %xmm0
    subsd   48(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   .L_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 144(%rsp)

    /* r3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   56(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   .L_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 152(%rsp)

    /* right weights and weighted sum */
    movsd   112(%rsp), %xmm0
    mulsd   .L_01(%rip), %xmm0
    movsd   120(%rsp), %xmm1
    mulsd   .L_06(%rip), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   .L_03(%rip), %xmm2

    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    movsd   136(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   144(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   152(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 160(%rsp)    /* right */

    /* left candidates */
    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   40(%rsp), %xmm0
    xorpd   %xmm0, %xmm0
    subsd   40(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   .L_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 168(%rsp)

    /* l2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   48(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   .L_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 176(%rsp)

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   56(%rsp), %xmm0
    mulsd   .L_11(%rip), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   .L_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 184(%rsp)

    /* left weights and weighted sum */
    movsd   112(%rsp), %xmm0
    mulsd   .L_03(%rip), %xmm0
    movsd   120(%rsp), %xmm1
    mulsd   .L_06(%rip), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   .L_01(%rip), %xmm2

    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    movsd   168(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   176(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   184(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 192(%rsp)    /* left */

    /* check (right - s2)*(s2 - left) <= 0 */
    movsd   56(%rsp), %xmm9     /* s2 */
    movsd   160(%rsp), %xmm10   /* right */
    movsd   %xmm10, %xmm11
    subsd   %xmm9, %xmm11       /* right - s2 */
    movsd   192(%rsp), %xmm12   /* left */
    movsd   %xmm9, %xmm13
    subsd   %xmm12, %xmm13      /* s2 - left */
    mulsd   %xmm11, %xmm13
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm13
    jbe     .L_clamp

    /* mixing with flat[i] */
    movsd   32(%rsp), %xmm8     /* flat[i] */

    /* mixed right = flat[i]*right + (1-flat[i])*s2 */
    movsd   %xmm8, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   .L_one(%rip), %xmm15
    subsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 160(%rsp)

    /* mixed left = flat[i]*left + (1-flat[i])*s2 */
    movsd   %xmm8, %xmm14
    mulsd   %xmm12, %xmm14
    movsd   .L_one(%rip), %xmm15
    subsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 192(%rsp)
    jmp     .L_store

.L_clamp:
    movsd   %xmm9, 160(%rsp)    /* right = s2 */
    movsd   %xmm9, 192(%rsp)    /* left = s2 */

.L_store:
    /* store qp[i*7+v] and qm[i*7+v] */
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    addq    %r11, %rax
    shlq    $3, %rax

    movq    %r13, %rdx
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, (%rdx,%rax)

    movq    %r12, %rdx
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, (%rdx,%rax)

    incl    %r11d
    jmp     .Lvar

.Lnextcell:
    /* density and pressure clamps */
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rdx   /* qm base for this cell */
    leaq    (%r13,%rax), %rcx   /* qp base for this cell */

    /* smalldens */
    movsd   8(%rsp), %xmm0
    movsd   (%rdx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    movsd   (%rcx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

    /* smallpres */
    movsd   16(%rsp), %xmm0
    movsd   32(%rdx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdx)
    movsd   32(%rcx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rcx)

    incq    %r10
    jmp     .Lloop

.Ldone:
    addq    $224, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.L13_12: .double 1.0833333333333333   /* 13/12 */
.L1_4:   .double 0.25
.L_eps:  .double 1e-36
.L_one:  .double 1.0
.L_7:    .double 7.0
.L_11:   .double 11.0
.L_6:    .double 6.0
.L_5:    .double 5.0
.L_01:   .double 0.1
.L_06:   .double 0.6
.L_03:   .double 0.3
.L_abs_mask: .quad 0x7fffffffffffffff
