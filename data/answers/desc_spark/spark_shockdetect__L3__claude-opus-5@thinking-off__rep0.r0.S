        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell j (j = -1 .. n) begins at q + 56*(j+1), 7 doubles per cell:
 *   +0  density
 *   +8  x-velocity
 *   +16 y-velocity
 *   +24 z-velocity
 *   +32 pressure
 *   +40 gamma
 *   +48 internal energy
 *
 * With r8 = &cell(i-1):
 *   cell(i-1): r8 +0..   cell(i): r8 +56..   cell(i+1): r8 +112..
 */
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        vmovapd %xmm0, %xmm7            /* xmm7 = tiny */
        vmovsd  .Lhalf(%rip), %xmm8     /* 0.5  */
        vmovsd  .Ltenth(%rip), %xmm9    /* 0.1  */

        xorq    %rcx, %rcx              /* i = 0 */
        movq    %rsi, %r8               /* &cell(-1) */

        .p2align 4
.Lloop:
        /* ---------------- pressure test ---------------- */
        vmovsd  32(%r8), %xmm1          /* pm = p(i-1) */
        vmovsd  88(%r8), %xmm2          /* p0 = p(i)   */
        vmovsd  144(%r8), %xmm3         /* pp = p(i+1) */

        vminsd  %xmm2, %xmm1, %xmm4
        vminsd  %xmm3, %xmm4, %xmm4     /* pmin */
        vmulsd  %xmm8, %xmm4, %xmm4     /* 0.5*pmin */

        vsubsd  %xmm1, %xmm3, %xmm5     /* pp - pm */
        vandpd  .Labsmask(%rip), %xmm5, %xmm5
        vmulsd  %xmm8, %xmm5, %xmm5     /* 0.5*|pp-pm| */

        xorl    %eax, %eax              /* assume not a shock */
        vcomisd %xmm4, %xmm5            /* 0.5|dp|  vs  0.5*pmin */
        jb      .Lstore                 /* less than -> no shock */
        jp      .Lstore                 /* unordered -> no shock */

        /* ---------------- velocity / sound speed test ---------------- */
        /* c = sqrt(gamma * p / rho'),  rho' = rho < tiny ? tiny : rho */

        vmovsd  (%r8), %xmm0            /* rho(i-1) */
        vmaxsd  %xmm7, %xmm0, %xmm0
        vmulsd  40(%r8), %xmm1, %xmm1   /* gamma*p  */
        vdivsd  %xmm0, %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1     /* c(i-1) */

        vmovsd  56(%r8), %xmm0          /* rho(i) */
        vmaxsd  %xmm7, %xmm0, %xmm0
        vmulsd  96(%r8), %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2     /* c(i) */

        vmovsd  112(%r8), %xmm0         /* rho(i+1) */
        vmaxsd  %xmm7, %xmm0, %xmm0
        vmulsd  152(%r8), %xmm3, %xmm3
        vdivsd  %xmm0, %xmm3, %xmm3
        vsqrtsd %xmm3, %xmm3, %xmm3     /* c(i+1) */

        vminsd  %xmm2, %xmm1, %xmm4
        vminsd  %xmm3, %xmm4, %xmm4     /* cmin */
        vmulsd  %xmm9, %xmm4, %xmm4     /* 0.1*cmin */
        vxorpd  .Lsignmask(%rip), %xmm4, %xmm4   /* -0.1*cmin */

        vmovsd  120(%r8), %xmm5         /* u(i+1) */
        vsubsd  8(%r8), %xmm5, %xmm5    /* u(i+1) - u(i-1) */
        vmulsd  %xmm8, %xmm5, %xmm5     /* 0.5*du */

        vcomisd %xmm5, %xmm4            /* -0.1*cmin  vs  0.5*du */
        jb      .Lstore                 /* -0.1cmin < 0.5du -> no shock */
        jp      .Lstore                 /* unordered -> no shock */
        movl    $1, %eax                /* both conditions hold */

.Lstore:
        cltq
        movq    %rax, (%rdx,%rcx,8)

        addq    $56, %r8
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lsignmask:
        .quad   0x8000000000000000
        .quad   0x8000000000000000
        .align  8
.Lhalf:
        .double 0.5
.Ltenth:
        .double 0.1

        .section .note.GNU-stack,"",@progbits
