#include <sys/asm.h>

/*
 * void scal(long n, double a, double *x)
 * System V AMD64 calling convention:
 *   RDI = n
 *   RSI = x
 *   XMM0 = a
 */
.text
.global scal
.type scal, @function
scal:
    /* Broadcast scalar 'a' (in xmm0) to all four lanes of ymm0 */
    vbroadcastsd  %xmm0, %ymm0

    /* RCX = n / 4  (vector loop count) */
    movq    %rdi, %rcx
    shrq    $2, %rcx

    /* RDI = n % 4  (remainder for scalar cleanup) */
    andq    $3, %rdi

    /* ---------- vector loop: 4 doubles per iteration ---------- */
    testq   %rcx, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1    # multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)          # store back
    addq    $32, %rsi              # advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

    /* ---------- scalar cleanup: 0-3 remaining elements ---------- */
.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    movsd   (%rsi), %xmm1          # load one double
    mulsd   %xmm0, %xmm1           # multiply by 'a' (low 64 bits of ymm0)
    movsd   %xmm1, (%rsi)          # store back
    addq    $8, %rsi               # advance by 8 bytes
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
