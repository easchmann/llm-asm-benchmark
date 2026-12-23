/*
 * double dot(long n, const double *x, const double *y)
 * Computes the dot product of two double-precision vectors of length n.
 * x86-64 assembly, AVX2, System V AMD64 ABI.
 */

    .section .text
    .align 16
    .globl dot
    .type dot, @function

dot:
    /* Arguments:
     *   RDI = n (long)
     *   RSI = x (const double *)
     *   RDX = y (const double *)
     * Return: XMM0 = sum
     */

    /* Compute vector iteration count (n/4) and remainder (n%4) */
    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4  (vector_count)
    mov     %rdi, %r8
    and     $3, %r8               # r8  = n % 4  (remainder)

    /* Zero the vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vectorized loop: process 4 doubles per iteration */
    test    %rcx, %rcx
    jz      .Lhorizontal          # skip if vector_count == 0

.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmovupd (%rdx), %ymm2         # load 4 doubles from y
    vmulpd  %ymm1, %ymm2, %ymm1   # ymm1 = ymm1 * ymm2
    vaddpd  %ymm0, %ymm1, %ymm0   # ymm0 += ymm1
    addq    $32, %rsi             # advance x pointer by 32 bytes (4 doubles)
    addq    $32, %rdx             # advance y pointer by 32 bytes
    decq    %rcx
    jnz     .Lvector_loop

    /* Horizontal reduction of ymm0 (4 partial sums) to a scalar in xmm0 */
.Lhorizontal:
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits of ymm0
    vaddpd  %xmm0, %xmm1, %xmm0       # xmm0 = low128 + high128 (two sums)
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[63:0] = sum of all 4 lanes

    /* Scalar remainder loop (0 to 3 iterations) */
    test    %r8, %r8
    jz      .Lreturn

.Lscalar_loop:
    movsd   (%rsi), %xmm1             # load x[i]
    movsd   (%rdx), %xmm2             # load y[i]
    mulsd   %xmm2, %xmm1              # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0              # accumulate
    addq    $8, %rsi                  # advance pointers by 8 bytes
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                        # avoid AVX-SSE transition penalty
    ret

    .size dot, .-dot
