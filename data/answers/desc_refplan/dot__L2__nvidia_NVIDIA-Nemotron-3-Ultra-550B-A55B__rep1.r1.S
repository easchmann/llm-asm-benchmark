.section .text
.globl dot
.type dot, @function
dot:
    /* System V AMD64 ABI:
     *   rdi = n (long)
     *   rsi = x (const double *)
     *   rdx = y (const double *)
     * Return value in xmm0 (double)
     */

    /* Initialize element index */
    xorq     %rcx, %rcx

    /* Clear vector accumulator (4 partial sums) */
    vxorpd   %ymm0, %ymm0, %ymm0

    /* Compute largest multiple of 4 <= n */
    movq     %rdi, %rax
    andq     $-4, %rax          /* rax = n & -4 */

    /* Vector loop: process 4 doubles per iteration */
    testq    %rax, %rax
    jz       .Lreduce
.Lvector_loop:
    vmovupd  (%rsi,%rcx,8), %ymm1       /* load x[i..i+3] */
    vmulpd   (%rdx,%rcx,8), %ymm1, %ymm1 /* multiply by y[i..i+3] */
    vaddpd   %ymm1, %ymm0, %ymm0         /* accumulate */
    addq     $4, %rcx
    cmpq     %rax, %rcx
    jl       .Lvector_loop

    /* Reduce 4 partial sums in ymm0 to a single scalar in xmm0[63:0] */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1       /* high 128 bits -> xmm1 */
    vaddpd       %xmm1, %xmm0, %xmm0    /* add high to low 128 bits */
    vmovhlps     %xmm0, %xmm1           /* xmm1[63:0] = xmm0[127:64] */
    vaddsd       %xmm1, %xmm0, %xmm0    /* sum the two remaining lanes */

    /* Scalar loop: handle remaining n % 4 elements */
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1        /* load x[i] */
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1 /* multiply by y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0         /* accumulate */
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper              /* avoid AVX-SSE transition penalty */
    ret
