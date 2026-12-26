/* 
 * x86-64 AVX2 implementation of BLAS dscal: x = a * x
 * void scal(long n, double a, double *x)
 *
 * Calling convention (System V AMD64):
 *   n  -> RDI
 *   a  -> XMM0
 *   x  -> RSI
 */
.text
.globl  scal
.type   scal, @function
.align  16
scal:
    /* Broadcast scalar 'a' to all four lanes of YMM0 */
    vbroadcastsd    %xmm0, %ymm0

    /* Vector loop count = n / 4 */
    mov     %rdi, %rcx
    shr     $2, %rcx              # rcx = n >> 2

    /* Remainder count = n % 4 */
    mov     %rdi, %rdx
    and     $3, %rdx              # rdx = n & 3

    /* Main vector loop: process 4 doubles per iteration */
    test    %rcx, %rcx
    jz      .Lscalar

.Lvector:
    vmovupd (%rsi), %ymm1         # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm1 * ymm0 (broadcasted a)
    vmovupd %ymm1, (%rsi)         # store back
    add     $32, %rsi             # advance pointer by 32 bytes
    dec     %rcx
    jnz     .Lvector

    /* Scalar cleanup loop for remaining 0-3 elements */
.Lscalar:
    test    %rdx, %rdx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1         # load one double
    mulsd   %xmm0, %xmm1          # multiply by original scalar a (still in xmm0)
    movsd   %xmm1, (%rsi)         # store back
    add     $8, %rsi
    dec     %rdx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size   scal, .-scal
