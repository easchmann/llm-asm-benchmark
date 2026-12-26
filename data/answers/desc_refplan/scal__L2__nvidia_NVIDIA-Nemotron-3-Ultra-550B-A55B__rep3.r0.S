/*
 * void scal(long n, double a, double *x)
 *
 * x = a * x  (in-place scaling of a double-precision vector of length n)
 * System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rsi.
 * AVX (256-bit) vector loop processes 4 doubles per iteration.
 * Tail loop handles 1-3 remaining elements with scalar instructions.
 */
#include <asm/asm.h>

.globl scal
.type scal, @function

scal:
    /* Broadcast scalar a (in xmm0) to all four lanes of ymm0. */
    vbroadcastsd    %xmm0, %ymm0

    /* Compute byte offset of the end of the vector-aligned part. */
    mov     %rdi, %rax            /* rax = n */
    and     $-4, %rax             /* rax = n_vec (multiple of 4) */
    shl     $3, %rax              /* rax = n_vec * 8 (byte offset) */

    /* Vector loop: process 4 doubles per iteration. */
    xor     %rcx, %rcx            /* rcx = byte index */
1:
    vmovupd (%rsi,%rcx), %ymm1    /* load 4 doubles */
    vmulpd  %ymm0, %ymm1, %ymm1   /* multiply by a */
    vmovupd %ymm1, (%rsi,%rcx)    /* store back */
    add     $32, %rcx             /* advance by 32 bytes (4 doubles) */
    cmp     %rax, %rcx
    jl      1b

    /* Tail loop: process remaining 0-3 elements. */
    shr     $3, %rax              /* rax = n_vec (element count) */
    sub     %rax, %rdi            /* rdi = n - n_vec (0..3) */
    jz      2f                    /* none left */

    /* rdi is now 1, 2, or 3. Use scalar instructions with xmm0. */
3:
    vmulsd  (%rsi,%rcx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx)
    add     $8, %rcx
    dec     %rdi
    jnz     3b

2:
    vzeroupper                    /* clean upper YMM state for SSE callers */
    ret

.size scal, .-scal
