/* axpy.S - AVX implementation of y = a*x + y */
#include <sys/asm.h>

.text
.balign 32
.globl axpy
.type axpy, @function

axpy:
    /* Arguments:
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (const double*)
     *   RDX = y (double*)
     */

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute vector loop count: RCX = n / 4 */
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    je 1f                      /* Skip vector loop if n < 4 */

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    .p2align 4
.Lvec_loop:
    vmovupd (%rsi), %ymm1      /* Load 4 doubles from x */
    vmovupd (%rdx), %ymm2      /* Load 4 doubles from y */
    vmulpd %ymm0, %ymm1, %ymm1 /* x * a */
    vaddpd %ymm1, %ymm2, %ymm2 /* y + a*x */
    vmovupd %ymm2, (%rdx)      /* Store result to y */
    add $32, %rsi              /* Advance x by 32 bytes */
    add $32, %rdx              /* Advance y by 32 bytes */
    dec %rcx
    jnz .Lvec_loop

1:  /* Remainder loop: handle n % 4 elements (0-3) */
    and $3, %rdi
    mov %rdi, %rax
    test %rax, %rax
    je .Ldone

    .p2align 4
.Lscalar_loop:
    movsd (%rsi), %xmm1        /* Load one double from x */
    mulsd %xmm0, %xmm1         /* Multiply by scalar a */
    addsd (%rdx), %xmm1        /* Add y element */
    movsd %xmm1, (%rdx)        /* Store back to y */
    add $8, %rsi               /* Advance x by 8 bytes */
    add $8, %rdx               /* Advance y by 8 bytes */
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                 /* Clean upper YMM state for SSE callers */
    ret

.size axpy, .-axpy
