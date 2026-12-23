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

    /* Broadcast scalar 'a' to all lanes of %ymm0 */
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx
    shrq    $3, %rcx        /* number of 4-double vectors */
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
