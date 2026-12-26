/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * The sound speeds are computed on the fly in a rolling window of three
 * (c[i-1], c[i], c[i+1]), so no temporary storage or calls are needed.
 *
 * Cell j (j = -1 .. n) starts at byte offset 56*(j+1) in q:
 *   +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 energy
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* COMPC base, dst
 *   dst = sqrt(gamma * p / max(rho, tiny)) for the cell whose base address is \base.
 *   Clobbers xmm1 and dst. Uses xmm15 = tiny.
 */
        .macro COMPC base, dst
        movsd   40(\base), %xmm1        /* gamma */
        mulsd   32(\base), %xmm1        /* gamma * p */
        movsd   0(\base), \dst          /* rho */
        maxsd   %xmm15, \dst            /* max(rho, tiny) */
        divsd   \dst, %xmm1             /* gamma*p / max(rho,tiny) */
        sqrtsd  %xmm1, \dst             /* c */
        .endm

spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movapd  %xmm0, %xmm15           /* tiny */

        /* constants */
        movabsq $0x3FE0000000000000, %rax   /* 0.5 */
        movq    %rax, %xmm14
        movabsq $0x3FB999999999999A, %rax   /* 0.1 */
        movq    %rax, %xmm13
        movabsq $0x7FFFFFFFFFFFFFFF, %rax   /* abs mask */
        movq    %rax, %xmm12

        /* r8 = base of cell i-1 (starts at cell -1 = q + 0) */
        movq    %rsi, %r8

        /* rolling window: xmm3 = c(i-1), xmm4 = c(i) */
        COMPC   %r8, %xmm3              /* c(-1) */
        leaq    56(%rsi), %r9
        COMPC   %r9, %xmm4              /* c(0) */

        xorl    %ecx, %ecx              /* i = 0 */

.Lloop:
        /* xmm5 = c(i+1); cell i+1 base = r8 + 112 */
        leaq    112(%r8), %r10
        COMPC   %r10, %xmm5

        /* pmin = min(p[i-1], p[i], p[i+1]) -> xmm6 */
        movsd   32(%r8), %xmm6
        minsd   88(%r8), %xmm6
        minsd   144(%r8), %xmm6

        /* cmin = min(c[i-1], c[i], c[i+1]) -> xmm7 */
        movapd  %xmm3, %xmm7
        minsd   %xmm4, %xmm7
        minsd   %xmm5, %xmm7

        /* div = 0.5*(u[i+1] - u[i-1]) -> xmm8 */
        movsd   120(%r8), %xmm8
        subsd   8(%r8), %xmm8
        mulsd   %xmm14, %xmm8

        /* grad = |0.5*(p[i+1] - p[i-1])| -> xmm9 */
        movsd   144(%r8), %xmm9
        subsd   32(%r8), %xmm9
        mulsd   %xmm14, %xmm9
        andpd   %xmm12, %xmm9

        /* h = 0.5*pmin -> xmm6 */
        mulsd   %xmm14, %xmm6

        /* -(0.1*cmin) -> xmm10 */
        movapd  %xmm7, %xmm11
        mulsd   %xmm13, %xmm11          /* 0.1*cmin */
        xorpd   %xmm10, %xmm10
        subsd   %xmm11, %xmm10          /* 0 - 0.1*cmin */

        xorl    %eax, %eax
        xorl    %r9d, %r9d

        /* A: grad >= h */
        comisd  %xmm6, %xmm9
        setae   %al

        /* B: -(0.1*cmin) >= div */
        comisd  %xmm8, %xmm10
        setae   %r9b

        andl    %r9d, %eax
        movq    %rax, (%rdx,%rcx,8)     /* shock[i] */

        /* slide window */
        movapd  %xmm4, %xmm3
        movapd  %xmm5, %xmm4

        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
