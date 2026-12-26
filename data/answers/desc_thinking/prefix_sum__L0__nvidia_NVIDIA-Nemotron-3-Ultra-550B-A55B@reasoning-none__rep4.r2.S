/* prefix_sum.S — inclusive prefix sum (scan) for int64 arrays
 *
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:  n in %rdi, a in %rsi, out in %rdx
 *
 * Implements:
 *     long s = 0;
 *     for (long i = 0; i < n; ++i) {
 *         s += a[i];
 *         out[i] = s;
 *     }
 *
 * Uses 256-bit AVX2 for the main loop (4 elements/iteration) and a
 * scalar epilogue. The routine is completely self-contained and does
 * not call any other function.
 */

.section .text
.align 16
.globl prefix_sum
.type prefix_sum,@function
prefix_sum:
    /* ------------------------------------------------------------
     * Register map (after prologue):
     *   %rdi = n                (remaining element count)
     *   %rsi = a                (input pointer, const long*)
     *   %rdx = out              (output pointer, long*)
     *   %xmm0 = running sum     (scalar, low 64 bits used)
     *   %rcx = loop counter
     * ------------------------------------------------------------ */

    testq   %rdi, %rdi          /* n == 0 ?  (spec says n>=1, but be safe) */
    jle     .Lreturn

    vxorpd  %xmm0, %xmm0, %xmm0 /* running sum = 0 */

    movq    %rdi, %rcx
    shrq    $2, %rcx            /* rcx = n / 4 */
    jz      .Lscalar            /* fewer than 4 elements → scalar path */

.Lvec_loop:
    /* load 4 input elements */
    vmovdqu (%rsi), %ymm1       /* unaligned load, 32 bytes */

    /* inclusive scan inside the vector:
     *   add adjacent pairs → [a0+a1, a2+a3, ...]
     *   add pairs of pairs → [a0+a1+a2+a3, ...]
     */
    vpslldq $8, %ymm1, %ymm2    /* shift left 8 bytes */
    vpaddq  %ymm1, %ymm2, %ymm1 /* step 1 */
    vpslldq $16, %ymm1, %ymm2   /* shift left 16 bytes */
    vpaddq  %ymm1, %ymm2, %ymm1 /* step 2 → inclusive scan in each 128-bit lane */

    /* add running sum from previous iteration */
    vpaddq  %ymm0, %ymm1, %ymm1 /* broadcast-add xmm0 to all 4 qwords of ymm1 */

    /* store results */
    vmovdqu %ymm1, (%rdx)

    /* broadcast the last element (index 3) of this chunk to all lanes
     * of %xmm0 for the next iteration.
     *   vpermq with imm8 = 0xFF replicates qword 3 across the vector.
     */
    vpermq  $0xFF, %ymm1, %ymm0
    vextracti128 $1, %ymm0, %xmm0   /* keep only low 128 bits (all lanes equal) */

    addq    $32, %rsi           /* advance input  pointer */
    addq    $32, %rdx           /* advance output pointer */
    decq    %rcx
    jnz     .Lvec_loop

    /* ------------------------------------------------------------
     * Scalar epilogue for remaining 0-3 elements
     * ------------------------------------------------------------ */
.Lscalar:
    /* remaining count = original n % 4 */
    andq    $3, %rdi
    jz      .Lreturn

    /* extract current running sum (low 64 bits of %xmm0) */
    vmovq   %xmm0, %rax         /* %rax = running sum */

.Lscalar_loop:
    movq    (%rsi), %rcx        /* load a[i] */
    addq    %rcx, %rax          /* running sum += a[i] */
    movq    %rax, (%rdx)        /* store out[i] */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                  /* clean AVX→SSE transition */
    ret

.size prefix_sum, .-prefix_sum
