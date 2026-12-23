/* double nrm2(long n, const double *x)
 *
 * Computes the Euclidean norm (2-norm) of a double-precision vector x of length n.
 * Uses AVX (256-bit) vector instructions for the main loop and scalar cleanup.
 * System V AMD64 ABI: n in rdi, x in rsi, returns double in xmm0.
 */
.section .text
.globl nrm2
.type nrm2, @function
.align 16

nrm2:
    /* rdi = n, rsi = x */
    movq    %rdi, %rax            /* rax = n */
    andq    $-4, %rax             /* rax = n & -4 (largest multiple of 4 <= n) */
    xorq    %rcx, %rcx            /* rcx = i = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = vector accumulator (4 doubles) = 0 */

    /* Vectorized loop: process 4 doubles per iteration */
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lvector_done         /* if i >= n_vec_limit, exit vector loop */

    vmovupd (%rsi,%rcx,8), %ymm1  /* load 4 doubles from x[i] (unaligned) */
    vmulpd  %ymm1, %ymm1, %ymm1   /* ymm1 = x[i]^2 (element-wise square) */
    vaddpd  %ymm1, %ymm0, %ymm0   /* ymm0 += ymm1 */
    addq    $4, %rcx              /* i += 4 */
    jmp     .Lvector_loop

.Lvector_done:
    /* Horizontal reduction of ymm0 (4 lanes) to xmm0 low lane */
    vextractf128 $1, %ymm0, %xmm1 /* xmm1 = high 128 bits of ymm0 (lanes 2,3) */
    vaddpd  %xmm1, %xmm0, %xmm0   /* xmm0 = low 128 bits + high 128 bits (lanes 0+2, 1+3) */
    vshufpd $1, %xmm0, %xmm0, %xmm1 /* xmm1 = swap the two doubles in xmm0 (lane 1 -> lane 0) */
    vaddsd  %xmm1, %xmm0, %xmm0   /* xmm0[0] += xmm1[0] (sum of all 4 lanes) */

    /* Scalar cleanup loop: process remaining elements (n % 4) */
    cmpq    %rdi, %rcx
    jge     .Lscalar_done         /* if i >= n, skip scalar loop */

.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1  /* load x[i] */
    vmulsd  %xmm1, %xmm1, %xmm1   /* xmm1 = x[i] * x[i] */
    vaddsd  %xmm1, %xmm0, %xmm0   /* accumulator += x[i]^2 */
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Lscalar_done:
    /* Final square root and return */
    vsqrtsd %xmm0, %xmm0, %xmm0   /* xmm0 = sqrt(accumulator) */
    vzeroupper                    /* clear upper YMM state for ABI compliance */
    ret

.size nrm2, .-nrm2
