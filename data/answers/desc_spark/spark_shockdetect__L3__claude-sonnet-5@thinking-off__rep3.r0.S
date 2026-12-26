/* call-id: 057175 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 *
 * cell i layout: q + 7*(i+1)*8 bytes = q + 56*(i+1)
 *   offset 0: density
 *   offset 8: x-velocity
 *   offset 32: pressure
 *   offset 40: gamma
 */

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          /* i = 0 */
    movsd   %xmm0, 8(%rsp)      /* spill tiny temporarily - wait need stack frame */
    /* Actually just keep tiny in xmm15 across loop (callee-saved not needed to preserve for SSE regs) */
    movsd   %xmm0, %xmm15

.Lloop:
    /* compute base addresses for cell i-1, i, i+1 */
    leaq    1(%rcx), %rax       /* i+1 (cell index +1 => array index i => matches q+56*(i+1)) */
    /* cell i-1 -> array index (i-1)+1 = i : addr = q + 56*i */
    movq    %rcx, %rax
    imulq   $56, %rax, %r8      /* r8 = addr offset for cell i-1 (index i in array) */
    /* cell i -> array index i+1 : addr = q + 56*(i+1) */
    leaq    1(%rcx), %rax
    imulq   $56, %rax, %r9      /* r9 = offset for cell i */
    /* cell i+1 -> array index i+2 : addr = q + 56*(i+2) */
    leaq    2(%rcx), %rax
    imulq   $56, %rax, %r10     /* r10 = offset for cell i+1 */

    addq    %rsi, %r8           /* r8 = &q[cell i-1] */
    addq    %rsi, %r9           /* r9 = &q[cell i] */
    addq    %rsi, %r10          /* r10 = &q[cell i+1] */

    /* load pressures */
    movsd   32(%r8), %xmm1      /* p(i-1) */
    movsd   32(%r9), %xmm2      /* p(i) */
    movsd   32(%r10), %xmm3     /* p(i+1) */

    /* half abs pressure diff: 0.5 * |p(i+1)-p(i-1)| */
    movsd   %xmm3, %xmm4
    subsd   %xmm1, %xmm4        /* p(i+1)-p(i-1) */
    movsd   %xmm4, %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6        /* -diff */
    maxsd   %xmm6, %xmm5        /* |diff| */
    mulsd   .Lhalf(%rip), %xmm5 /* 0.5*|diff| */

    /* min pressure among the three */
    movsd   %xmm1, %xmm6
    minsd   %xmm2, %xmm6
    minsd   %xmm3, %xmm6        /* min p */
    mulsd   .Lhalf(%rip), %xmm6 /* 0.5*min p */

    /* condition1: xmm5 >= xmm6 */
    comisd  %xmm6, %xmm5
    setae   %al
    movzbl  %al, %eax
    movl    %eax, %r11d         /* cond1 result in r11d */

    /* load densities */
    movsd   0(%r8), %xmm1       /* rho(i-1) */
    movsd   0(%r9), %xmm2       /* rho(i) */
    movsd   0(%r10), %xmm3      /* rho(i+1) */

    /* apply tiny floor */
    movsd   %xmm1, %xmm4
    maxsd   %xmm15, %xmm4
    movsd   %xmm4, %xmm1         /* rho(i-1) floored */
    movsd   %xmm2, %xmm4
    maxsd   %xmm15, %xmm4
    movsd   %xmm4, %xmm2
    movsd   %xmm3, %xmm4
    maxsd   %xmm15, %xmm4
    movsd   %xmm4, %xmm3

    /* load gammas */
    movsd   40(%r8), %xmm7      /* gamma(i-1) */
    movsd   40(%r9), %xmm8      /* gamma(i) */
    movsd   40(%r10), %xmm9     /* gamma(i+1) */

    /* need original pressures again (p1,p2,p3) - reload */
    movsd   32(%r8), %xmm10
    movsd   32(%r9), %xmm11
    movsd   32(%r10), %xmm12

    /* cs(i-1) = sqrt(gamma(i-1)*p(i-1)/rho_floored(i-1)) */
    mulsd   %xmm10, %xmm7
    divsd   %xmm1, %xmm7
    sqrtsd  %xmm7, %xmm7

    /* cs(i) */
    mulsd   %xmm11, %xmm8
    divsd   %xmm2, %xmm8
    sqrtsd  %xmm8, %xmm8

    /* cs(i+1) */
    mulsd   %xmm12, %xmm9
    divsd   %xmm3, %xmm9
    sqrtsd  %xmm9, %xmm9

    /* min cs */
    movsd   %xmm7, %xmm13
    minsd   %xmm8, %xmm13
    minsd   %xmm9, %xmm13

    /* x-velocity diff: 0.5*(u(i+1)-u(i-1)) */
    movsd   8(%r10), %xmm0       /* u(i+1) */
    movsd   8(%r8), %xmm1        /* u(i-1) */
    subsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0

    /* threshold: -0.1 * min_cs */
    movsd   %xmm13, %xmm2
    mulsd   .Lnegtenth(%rip), %xmm2

    /* condition2: xmm0 <= xmm2 */
    comisd  %xmm0, %xmm2
    setae   %al                 /* xmm2 >= xmm0  <=> xmm0 <= xmm2 */
    movzbl  %al, %eax

    andl    %eax, %r11d         /* cond1 && cond2 */

    movq    %r11, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5
.Lnegtenth:
    .double -0.1

.size spark_shockdetect, .-spark_shockdetect
