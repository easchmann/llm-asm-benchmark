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
    subq    $216, %rsp          /* 21 doubles: 7 vars * 3 stencils */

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

    /* index calculations: base_q = q + 7*(i+2) */
    leaq    (%r10,%r10,2), %rax /* 3*i */
    addq    $2, %rax            /* i+2 */
    leaq    (%rax,%rax,2), %rax /* 7*(i+2) */
    shlq    $3, %rax            /* byte offset */
    addq    %rbx, %rax
    movq    %rax, 24(%rsp)      /* base_q */

    /* base_flat = flat + i */
    leaq    (%r14,%r10,8), %rax
    movsd   (%rax), %xmm8       /* flat[i] */
    movsd   %xmm8, 32(%rsp)

    /* process 7 variables */
    xorl    %r11d, %r11d        /* v = 0 */
.Lvar:
    cmpl    $7, %r11d
    jge     .Lnextcell

    /* s0..s4 = q[(i-2+v_offset)] */
    movq    24(%rsp), %rax
    movl    %r11d, %ecx
    leaq    (%rcx,%rcx,2), %rcx /* 3*v?? actually 7*v per cell */
    /* we compute below as byte offset: */
    imulq   $8, %rcx, %rcx
    # no: use 7*v offset:
    movl    %r11d, %edx
    imulq   $8, %rdx, %rdx
    imulq   $7, %rdx, %rdx
    leaq    (%rax,%rdx), %rbx_  /* not needed, we'll use rax+offset directly */

    /* Load s2 (current cell) */
    movsd   -16(%rax,%r11,8), %xmm0  /* q[7*(i+2)+v - 16]? we'll compute carefully */

    /* Let's recompute properly: each var offset v corresponds to +8*v */
    /* s0 = q[(i-2)] + v ; offset -16 doubles */
    movq    24(%rsp), %rcx
    movl    %r11d, %edx
    movsd   -112(%rcx,%rdx,8), %xmm1   /* wait, per cell 7 doubles, so -2 cells: -16*7? */
    /* Better method: use loop unrolled manually – simpler */

    /* Compute offsets: relative to base_q (cell i) */
    # s0: cell i-2 -> -14 doubles = -112 bytes
    # s1: cell i-1 -> -7 doubles = -56
    # s2: cell i   -> 0
    # s3: cell i+1 -> +7 doubles = 56
    # s4: cell i+2 -> +14 doubles = 112

    movq    24(%rsp), %rax
    movl    %r11d, %ecx
    imulq   $8, %rcx, %rcx

    movsd   -112(%rax,%rcx), %xmm1    /* s0 */
    movsd   -56(%rax,%rcx),  %xmm2    /* s1 */
    movsd   0(%rax,%rcx),    %xmm3    /* s2 */
    movsd   56(%rax,%rcx),   %xmm4    /* s3 */
    movsd   112(%rax,%rcx),  %xmm5    /* s4 */

    /* Store s0..s4 in stack */
    movsd   %xmm1, 40(%rsp)
    movsd   %xmm2, 48(%rsp)
    movsd   %xmm3, 56(%rsp)
    movsd   %xmm4, 64(%rsp)
    movsd   %xmm5, 72(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0   /* t1 = s0-2*s1+s2 */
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
    addsd   %xmm0, %xmm0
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
    addsd   %xmm0, %xmm0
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

    /* candidates for right */
    /* r1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   40(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   48(%rsp), %xmm1
    movsd   .L_7(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    movsd   .L_11(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 136(%rsp)

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   48(%rsp), %xmm0
    xorpd   %xmm0, %xmm0
    subsd   48(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    movsd   .L_5(%rip), %xmm2
    mulsd   %xmm2, %xmm1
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
    movsd   .L_5(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 152(%rsp)

    /* weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 then normalize */
    movsd   112(%rsp), %xmm0
    mulsd   .L_01(%rip), %xmm0
    movsd   120(%rsp), %xmm1
    mulsd   .L_06(%rip), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   .L_03(%rip), %xmm2

    /* sum = w1+w2+w3 */
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    /* w1/=sum; w2/=sum; w3/=sum */
    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    /* right = w1*r1 + w2*r2 + w3*r3 */
    movsd   136(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   144(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   152(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 160(%rsp)

    /* Candidates for left */
    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   40(%rsp), %xmm0
    xorpd   %xmm0, %xmm0
    subsd   40(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    movsd   .L_5(%rip), %xmm2
    mulsd   %xmm2, %xmm1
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
    movsd   .L_5(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 176(%rsp)

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   56(%rsp), %xmm0
    movsd   .L_11(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    movsd   .L_7(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .L_6(%rip), %xmm0
    movsd   %xmm0, 184(%rsp)

    /* left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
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
    movsd   %xmm4, 192(%rsp)

    /* mixing with flat[i]: */
    movsd   32(%rsp), %xmm8      /* flat[i] */
    movsd   56(%rsp), %xmm9      /* s2 */
    movsd   160(%rsp), %xmm10    /* right */
    movsd   %xmm10, %xmm11
    subsd   %xmm9, %xmm11        /* right - s2 */
    movsd   192(%rsp), %xmm12    /* left */
    movsd   %xmm9, %xmm13
    subsd   %xmm12, %xmm13       /* s2 - left */
    mulsd   %xmm11, %xmm13
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm13
    jbe     .L_clamp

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
    /* store to qp[i*7+v] and qm[i*7+v] */
    movq    %r13, %rdx
    movl    %r11d, %ecx
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, (%rdx,%rax)
    movq    %r12, %rdx
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, (%rdx,%rax)

    /* increment v */
    incl    %r11d
    jmp     .Lvar

.Lnextcell:
    /* density and pressure clamps */
    /* For each variable index 0 (density) and 4 (pressure), ensure min */
    /* We'll do per cell: compute offsets */
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rdx   /* qm base */
    leaq    (%r13,%rax,8), %rcx   /* qp base */

    /* get smalldens */
    movsd   8(%rsp), %xmm0
    /* qm[0] = max(qm[0], smalldens) */
    movsd   (%rdx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    /* qp[0] */
    movsd   (%rcx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

    /* smallpres */
    movsd   16(%rsp), %xmm0
    /* qm[4] */
    movsd   32(%rdx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdx)
    /* qp[4] */
    movsd   32(%rcx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rcx)

    /* next i */
    incq    %r10
    jmp     .Lloop

.Ldone:
    addq    $216, %rsp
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
