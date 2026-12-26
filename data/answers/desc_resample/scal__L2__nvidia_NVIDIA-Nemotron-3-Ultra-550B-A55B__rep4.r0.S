/* 
 * Vector scaling: x = a * x
 * void scal(long n, double a, double *x)
 * 
 * System V AMD64 ABI:
 *   n  -> RDI
 *   a  -> XMM0
 *   x  -> RSI
 */

.section .text
.global scal
.type scal, @function

scal:
    /* Check for zero or negative n (though n >= 1 per spec) */
    test    %rdi, %rdi
    jle     .Lend

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd    %xmm0, %ymm0

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    mov     %rdi, %rcx
    shr     $2, %rcx            /* rcx = n / 4 */
    jz      .Lremainder         /* if n < 4, skip vector loop */

.Lvector_loop:
    vmovupd (%rsi), %ymm1       /* load 4 doubles (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1 /* multiply by scalar */
    vmovupd %ymm1, (%rsi)       /* store back */
    add     $32, %rsi           /* advance pointer by 4*8 bytes */
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    /* Handle remaining 1-3 elements with scalar SSE2 */
    and     $3, %rdi            /* rdi = n % 4 */
    jz      .Lcleanup
    mov     %rdi, %rcx

.Lscalar_loop:
    movsd   (%rsi), %xmm1       /* load one double */
    mulsd   %xmm0, %xmm1        /* multiply by scalar (xmm0 still holds original a) */
    movsd   %xmm1, (%rsi)       /* store back */
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop

.Lcleanup:
    /* Avoid AVX-to-SSE transition penalty */
    vzeroupper

.Lend:
    ret

.size scal, .-scal
