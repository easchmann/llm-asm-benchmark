/* spark_rkupdate - x86-64 SSE2 implementation
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1
 *   xmm3 = c2
 *   xmm4 = c3
 *   xmm5 = smalldens
 *   xmm6 = smalle
 */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $64, %rsp

    /* stack layout:
       0(%rsp)  = c1
       8(%rsp)  = c2
       16(%rsp) = c3negratio = c3*(-(dt/dx))
       24(%rsp) = smalldens
       32(%rsp) = smalle
       40(%rsp) = 0.5 constant
    */

    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    movsd   %xmm2, 0(%rsp)      /* c1 */
    movsd   %xmm3, 8(%rsp)      /* c2 */
    movsd   %xmm5, 24(%rsp)     /* smalldens */
    movsd   %xmm6, 32(%rsp)     /* smalle */

    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1        /* xmm1 = -(dt/dx) */
    mulsd   %xmm1, %xmm4         /* xmm4 = c3 * -(dt/dx) */
    movsd   %xmm4, 16(%rsp)      /* c3negratio */

    /* set up 0.5 constant */
    movl    $1072693248, %eax   /* high 32 bits of 0.5 as double (0x3FE00000) */
    movl    %eax, 44(%rsp)
    movl    $0, 40(%rsp)

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r8           /* n */
    movq    %rsi, %r9           /* s0 ptr */
    movq    %rdx, %r10          /* s ptr */
    movq    %rcx, %r11          /* flux ptr */
    xorq    %r12, %r12          /* i = 0 */

.Lloop:
    movq    %r12, %rax
    imulq   $48, %rax, %rax
    leaq    (%r9,%rax), %r13     /* &s0[cell] */
    leaq    (%r10,%rax), %r14    /* &s[cell] */

    movq    %r12, %rax
    imulq   $40, %rax, %rax
    leaq    (%r11,%rax), %r15    /* &flux[i] (left face) */
    leaq    40(%r15), %rbp       /* &flux[i+1] (right face) */

    movsd   0(%r13), %xmm8       /* rho0 */
    movsd   8(%r13), %xmm9       /* vx0 */
    movsd   16(%r13), %xmm10     /* vy0 */
    movsd   24(%r13), %xmm11     /* vz0 */
    movsd   32(%r13), %xmm12     /* E0 */

    movsd   0(%r14), %xmm13      /* rho */
    movsd   8(%r14), %xmm14      /* vx */
    movsd   16(%r14), %xmm15     /* vy */
    movsd   24(%r14), %xmm1      /* vz */
    movsd   32(%r14), %xmm2      /* E */

    /* U0 components (k1..k4), U0_0 stays rho0 in xmm8 */
    mulsd   %xmm8, %xmm9          /* U0_1 = rho0*vx0 */
    mulsd   %xmm8, %xmm10         /* U0_2 = rho0*vy0 */
    mulsd   %xmm8, %xmm11         /* U0_3 = rho0*vz0 */
    mulsd   %xmm8, %xmm12         /* U0_4 = rho0*E0 */

    /* Us components (k1..k4), Us_0 stays rho in xmm13 */
    mulsd   %xmm13, %xmm14        /* Us_1 = rho*vx */
    mulsd   %xmm13, %xmm15        /* Us_2 = rho*vy */
    mulsd   %xmm13, %xmm1         /* Us_3 = rho*vz */
    mulsd   %xmm13, %xmm2         /* Us_4 = rho*E */

    /* Now compute W[k] = c1*U0[k] + c2*Us[k] + c3negratio*(flux_r[k]-flux_l[k])
       Load constants fresh each time from stack to avoid clobbering issues. */

    /* --- k=0 --- */
    movsd   0(%r15), %xmm0
    movsd   0(%rbp), %xmm3
    subsd   %xmm0, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   0(%rsp), %xmm5
    mulsd   %xmm5, %xmm8
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm8
    addsd   %xmm3, %xmm8       /* W0 in xmm8 */

    /* --- k=1 --- */
    movsd   8(%r15), %xmm0
    movsd   8(%rbp), %xmm3
    subsd   %xmm0, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   0(%rsp), %xmm5
    mulsd   %xmm5, %xmm9
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm9
    addsd   %xmm3, %xmm9       /* W1 in xmm9 */

    /* --- k=2 --- */
    movsd   16(%r15), %xmm0
    movsd   16(%rbp), %xmm3
    subsd   %xmm0, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   0(%rsp), %xmm5
    mulsd   %xmm5, %xmm10
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm15
    addsd   %xmm15, %xmm10
    addsd   %xmm3, %xmm10      /* W2 in xmm10 */

    /* --- k=3 --- */
    movsd   24(%r15), %xmm0
    movsd   24(%rbp), %xmm3
    subsd   %xmm0, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   0(%rsp), %xmm5
    mulsd   %xmm5, %xmm11
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm11
    addsd   %xmm3, %xmm11      /* W3 in xmm11 */

    /* --- k=4 --- */
    movsd   32(%r15), %xmm0
    movsd   32(%rbp), %xmm3
    subsd   %xmm0, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   0(%rsp), %xmm5
    mulsd   %xmm5, %xmm12
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm12
    addsd   %xmm3, %xmm12      /* W4 in xmm12 */

    /* rho' = max(W0, smalldens) */
    movsd   24(%rsp), %xmm0
    maxsd   %xmm0, %xmm8        /* rho' in xmm8 */

    movsd   %xmm8, %xmm7         /* keep a copy of rho' for later use */

    divsd   %xmm8, %xmm9         /* vx' */
    divsd   %xmm7, %xmm10        /* vy' */
    divsd   %xmm7, %xmm11        /* vz' */
    divsd   %xmm7, %xmm12        /* W4/rho' */

    movsd   32(%rsp), %xmm0      /* smalle */
    maxsd   %xmm0, %xmm12         /* E' in xmm12 */

    movsd   %xmm9, %xmm1
    mulsd   %xmm9, %xmm1          /* vx'^2 */
    movsd   %xmm10, %xmm2
    mulsd   %xmm10, %xmm2         /* vy'^2 */
    addsd   %xmm2, %xmm1
    movsd   %xmm11, %xmm3
    mulsd   %xmm11, %xmm3         /* vz'^2 */
    addsd   %xmm3, %xmm1          /* sum of squares */
    mulsd   40(%rsp), %xmm1       /* * 0.5 */

    movsd   %xmm12, %xmm4
    subsd   %xmm1, %xmm4           /* E' - 0.5*vsq */
    movsd   32(%rsp), %xmm0        /* smalle */
    maxsd   %xmm0, %xmm4            /* e' */

    movsd   %xmm8, 0(%r14)
    movsd   %xmm9, 8(%r14)
    movsd   %xmm10, 16(%r14)
    movsd   %xmm11, 24(%r14)
    movsd   %xmm12, 32(%r14)
    movsd   %xmm4, 40(%r14)

    incq    %r12
    cmpq    %r8, %r12
    jl      .Lloop

.Ldone:
    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spark_rkupdate, .-spark_rkupdate
