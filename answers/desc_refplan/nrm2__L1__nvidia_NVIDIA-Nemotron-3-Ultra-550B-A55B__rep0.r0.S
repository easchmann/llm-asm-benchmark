/* double nrm2(long n, const double *x)
 *
 * Computes the Euclidean norm (2-norm) of a double-precision vector x of length n.
 * Uses AVX2 (256-bit) vector instructions for the main loop and scalar cleanup.
 * System V AMD64 ABI: n in rdi, x in rsi, returns double in xmm0.
 */
.section .text
.global nrm2
.type nrm2, @function
.align 16

nrm2:
    /* rdi = n, rsi = x */
    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n & -4 (largest multiple of 4 <= n) */
    xor     rcx, rcx            /* rcx = i = 0 */
    vxorpd  ymm0, ymm0, ymm0    /* ymm0 = vector accumulator (4 doubles) = 0 */

    /* Vectorized loop: process 4 doubles per iteration */
.Lvector_loop:
    cmp     rcx, rax
    jge     .Lvector_done       /* if i >= n_vec_limit, exit vector loop */

    vmovupd ymm1, [rsi + rcx*8] /* load 4 doubles from x[i] (unaligned) */
    vmulpd  ymm1, ymm1, ymm1    /* ymm1 = x[i]^2 (element-wise square) */
    vaddpd  ymm0, ymm0, ymm1    /* ymm0 += ymm1 */
    add     rcx, 4              /* i += 4 */
    jmp     .Lvector_loop

.Lvector_done:
    /* Horizontal reduction of ymm0 (4 lanes) to xmm0 low lane */
    vextractf128 xmm1, ymm0, 1  /* xmm1 = high 128 bits of ymm0 (lanes 2,3) */
    vaddpd  xmm0, xmm0, xmm1    /* xmm0 = low 128 bits + high 128 bits (lanes 0+2, 1+3) */
    vshufpd xmm1, xmm0, xmm0, 1 /* xmm1 = swap the two doubles in xmm0 (lane 1 -> lane 0) */
    vaddsd  xmm0, xmm0, xmm1    /* xmm0[0] += xmm1[0] (sum of all 4 lanes) */

    /* Scalar cleanup loop: process remaining elements (n % 4) */
    cmp     rcx, rdi
    jge     .Lscalar_done       /* if i >= n, skip scalar loop */

.Lscalar_loop:
    vmovsd  xmm1, [rsi + rcx*8] /* load x[i] */
    vmulsd  xmm1, xmm1, xmm1    /* xmm1 = x[i] * x[i] */
    vaddsd  xmm0, xmm0, xmm1    /* accumulator += x[i]^2 */
    add     rcx, 1
    cmp     rcx, rdi
    jl      .Lscalar_loop

.Lscalar_done:
    /* Final square root and return */
    vsqrtsd xmm0, xmm0, xmm0    /* xmm0 = sqrt(accumulator) */
    vzeroupper                  /* clear upper YMM state for ABI compliance */
    ret

.size nrm2, .-nrm2
