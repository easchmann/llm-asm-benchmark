#include <stddef.h>

.text
.balign 16
.globl axpy
.type axpy, @function

axpy:
    /* System V AMD64 calling convention:
     * RDI = n (long)
     * RSI = a (double)
     * RDX = x (const double*)
     * RCX = y (double*)
     * Returns: void
     */

    testq   %rdi, %rdi
    jle     .Lexit                  /* n <= 0, nothing to do */

    vmovsd  %xmm1, %xmm0            /* broadcast scalar 'a' to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Align y (RCX) to 32-byte boundary for aligned AVX stores */
    movq    %rcx, %r8               /* r8 = y */
    movq    %rcx, %r9
    andq    $31, %r9                /* r9 = misalignment in bytes (0-31) */
    shrq    $3, %r9                 /* r9 = misalignment in elements (0-3) */
    jz      .Laligned_start         /* y already aligned */

    /* Scalar prologue to align y */
    movq    %rdi, %r10              /* r10 = n */
    cmpq    %r10, %r9
    cmovg   %r10, %r9               /* r9 = min(n, misalignment) */
    subq    %r9, %r10               /* r10 = remaining n */
    testq   %r9, %r9
    jz      .Lvector_loop

.Lscalar_prologue:
    vmovsd  (%rdx), %xmm1           /* load x[i] */
    vmulsd  %xmm0, %xmm1, %xmm1     /* x[i] * a */
    vaddsd  (%rcx), %xmm1, %xmm1    /* y[i] + x[i]*a */
    vmovsd  %xmm1, (%rcx)           /* store y[i] */
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r9
    jnz     .Lscalar_prologue

    movq    %r10, %rdi              /* update n */
    testq   %rdi, %rdi
    jz      .Lexit

.Laligned_start:
    /* Vectorized main loop: process 4 doubles per iteration (256-bit) */
    movq    %rdi, %r10
    andq    $-4, %r10               /* round down to multiple of 4 */
    jz      .Lscalar_epilogue

    /* Use indexed addressing to avoid pointer updates in loop */
    xorl    %eax, %eax
    subq    %r10, %rdi              /* rdi = remaining elements (n % 4) */

.Lvector_loop:
    vmovapd (%rdx,%rax,8), %ymm1    /* load 4 x elements (aligned load ok for x) */
    vfmadd231pd (%rcx,%rax,8), %ymm0, %ymm1  /* y += a*x */
    vmovapd %ymm1, (%rcx,%rax,8)    /* store 4 y elements (aligned) */
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .Lvector_loop

    /* Scalar epilogue for remaining 0-3 elements */
    testq   %rdi, %rdi
    jz      .Lexit

    leaq    (%rdx,%rax,8), %rdx     /* advance x pointer */
    leaq    (%rcx,%rax,8), %rcx     /* advance y pointer */

.Lscalar_epilogue:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rcx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lscalar_epilogue

.Lexit:
    vzeroupper
    ret

.size axpy, .-axpy
