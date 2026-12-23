.text
.globl scal
.type scal, @function
scal:
    /* System V AMD64 ABI:
     *   n  -> %rdi (long)
     *   a  -> %xmm0 (double)
     *   x  -> %rsi (double *)
     */

    testq   %rdi, %rdi
    jle     .Lend

    /* Broadcast scalar 'a' (in %xmm0) to all 4 lanes of %ymm0.
     * vpbroadcastq is the canonical AVX2 way to broadcast a 64-bit value
     * from an XMM register to all lanes of a YMM register. */
    vpbroadcastq %xmm0, %ymm0

    /* Vector loop: process 4 doubles (32 bytes) per iteration.
     * %rcx = n / 4 */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvector_loop

    /* Remaining elements (n % 4) */
    andq    $3, %rdi
    jz      .Lend

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    ret
.size scal, .-scal
