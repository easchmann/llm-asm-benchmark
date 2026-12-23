/* AXPY: y = a*x + y
 * void axpy(long n, double a, const double *x, double *y)
 * x86-64, System V ABI, AVX2 (no AVX-512)
 */
#include <asm/asm.h>

.section .text
.global axpy
.type axpy, @function
axpy:
    /* rdi = n, rsi = x, rdx = y, xmm0 = a */
    vbroadcastsd ymm0, xmm0          /* broadcast a to all 4 lanes of ymm0 */

    mov     rcx, rdi                 /* rcx = n */
    shr     rcx, 2                   /* rcx = n/4 (vector iterations) */
    xor     rax, rax                 /* rax = element index (0,4,8,...) */

    test    rcx, rcx
    jz      .Lscalar                 /* if n<4, skip vector loop */

.Lvector:
    vmovupd ymm1, [rsi + rax*8]      /* load 4 doubles from x */
    vmulpd  ymm1, ymm1, ymm0         /* multiply by a */
    vaddpd  ymm1, ymm1, [rdx + rax*8]/* add y */
    vmovupd [rdx + rax*8], ymm1      /* store result to y */

    add     rax, 4
    dec     rcx
    jnz     .Lvector

.Lscalar:
    and     rdi, 3                   /* rdi = n % 4 (remainder) */
    mov     rcx, rdi                 /* rcx = remainder count */
    test    rcx, rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   xmm1, [rsi + rax*8]      /* load x[i] */
    mulsd   xmm1, xmm0               /* xmm1 *= a (low 64 bits of ymm0) */
    addsd   xmm1, [rdx + rax*8]      /* xmm1 += y[i] */
    movsd   [rdx + rax*8], xmm1      /* store y[i] */

    inc     rax
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size axpy, .-axpy
