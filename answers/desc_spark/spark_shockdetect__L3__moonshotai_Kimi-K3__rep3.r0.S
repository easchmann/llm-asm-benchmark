/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V ABI:
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell layout: 7 doubles per cell; cell k (k = -1 .. n) starts at
 *   q + 8*7*(k+1) bytes.
 *   +0  density
 *   +8  x-velocity
 *   +16 y-velocity
 *   +24 z-velocity
 *   +32 pressure
 *   +40 gamma
 *   +48 internal energy per unit volume
 *
 * For i = 0 .. n-1 (r8 = base of cell i-1, advanced by 56 bytes/iter):
 *   c(k)   = sqrt(gamma*p / max(density, tiny))
 *   cond1  = 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p(i-1), p(i), p(i+1))
 *   cond2  = 0.5*(u(i+1)-u(i-1)) <= -0.1*min(c(i-1), c(i), c(i+1))
 *   shock[i] = cond1 && cond2
 */
    .text
    .p2align 4
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .LChalf(%rip), %xmm14       /* 0.5              */
    vmovsd  .LCneg01(%rip), %xmm15      /* -0.1             */
    vmovsd  .LCabs(%rip), %xmm13        /* 0x7fff... mask   */

    movq    %rsi, %r8                   /* r8 = &q[7*(i-1+1)] = cell i-1 */

    .p2align 4
.Lloop:
    /* --- load velocities and pressures ----------------------------- */
    vmovsd    8(%r8), %xmm1             /* u(i-1) */
    vmovsd  120(%r8), %xmm2             /* u(i+1) */
    vmovsd   32(%r8), %xmm3             /* p(i-1) */
    vmovsd   88(%r8), %xmm4             /* p(i)   */
    vmovsd  144(%r8), %xmm5             /* p(i+1) */

    /* --- sound speed of cell i-1 ---------------------------------- */
    vmovsd    0(%r8), %xmm10            /* density(i-1) */
    vmaxsd  %xmm0, %xmm10, %xmm10       /* max(density, tiny) */
    vdivsd  %xmm10, %xmm3, %xmm11       /* p / d */
    vmovsd   40(%r8), %xmm12            /* gamma(i-1) */
    vmulsd  %xmm12, %xmm11, %xmm11      /* gamma*p/d */
    vsqrtsd %xmm11, %xmm11, %xmm9       /* c(i-1) */

    /* --- sound speed of cell i, accumulate min -------------------- */
    vmovsd   56(%r8), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm4, %xmm11
    vmovsd   96(%r8), %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm11      /* c(i) */
    vminsd  %xmm11, %xmm9, %xmm9

    /* --- sound speed of cell i+1, accumulate min ------------------- */
    vmovsd  112(%r8), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm5, %xmm11
    vmovsd  152(%r8), %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm11      /* c(i+1) */
    vminsd  %xmm11, %xmm9, %xmm9        /* cmin = min(c(i-1),c(i),c(i+1)) */

    /* --- cond2: 0.5*(u(i+1)-u(i-1)) <= -0.1*cmin ------------------- */
    vsubsd  %xmm1, %xmm2, %xmm8         /* u(i+1)-u(i-1) */
    vmulsd  %xmm14, %xmm8, %xmm8        /* * 0.5 */
    vmulsd  %xmm15, %xmm9, %xmm9        /* -0.1 * cmin */
    vucomisd %xmm8, %xmm9               /* rhs >= lhs ? */
    setae   %al                         /* al = cond2 */

    /* --- cond1: 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p) ------------------ */
    vsubsd  %xmm3, %xmm5, %xmm6         /* p(i+1)-p(i-1) */
    vandpd  %xmm13, %xmm6, %xmm6        /* absolute value */
    vmulsd  %xmm14, %xmm6, %xmm6        /* * 0.5 */
    vminsd  %xmm3, %xmm4, %xmm7         /* min(p(i-1), p(i)) */
    vminsd  %xmm5, %xmm7, %xmm7         /* min of all three pressures */
    vmulsd  %xmm14, %xmm7, %xmm7        /* * 0.5 */
    vucomisd %xmm7, %xmm6               /* lhs >= rhs ? */
    setae   %cl                         /* cl = cond1 */

    /* --- combine and store ----------------------------------------- */
    andb    %cl, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx)                /* shock[i] = 0 or 1 */

    addq    $8, %rdx
    addq    $56, %r8                    /* next cell */
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.LChalf:
    .quad   0x3FE0000000000000          /*  0.5  */
.LCneg01:
    .quad   0xBFB999999999999A          /* -0.1  */
.LCabs:
    .quad   0x7FFFFFFFFFFFFFFF          /* clear sign bit */

    .section .note.GNU-stack,"",@progbits
