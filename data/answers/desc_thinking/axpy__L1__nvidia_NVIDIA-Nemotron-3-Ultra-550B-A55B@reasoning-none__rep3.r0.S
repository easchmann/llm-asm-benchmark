#include <sys/asm.h>

    .text
    .globl  axpy
    .type   axpy, @function
    .align  32
axpy:
    .cfi_startproc
    /* System V AMD64 ABI:
     *   RDI = n       (long)
     *   XMM0 = a      (double)
     *   RSI = x       (const double*)
     *   RDX = y       (double*)
     *
     * Loop with AVX2 256-bit loads/stores (4 doubles per iteration)
     * and a scalar tail.
     */

    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast scalar 'a' to all lanes of a YMM register */
    vbroadcastsd    %xmm0, %ymm0

    /* Number of 4-element chunks */
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Lscalar

    /* Align Y (destination) to 32-byte boundary for aligned stores.
     * We peel up to 3 elements until (y % 32) == 0.
     */
    movq    %rdx, %rcx
    andq    $31, %rcx          /* misalignment in bytes */
    testq   %rcx, %rcx
    je      .Lvec_aligned

    /* Misaligned: peel 1..3 elements */
    negq    %rcx
    shrq    $3, %rcx           /* number of elements to peel (1-3) */
    cmpq    %rax, %rcx
    cmova   %rax, %rcx         /* don't peel more than we have chunks*4 */
    testq   %rcx, %rcx
    je      .Lvec_aligned

.Lpeel:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lpeel

    /* Update remaining chunk count */
    subq    %rcx, %rax
    testq   %rax, %rax
    je      .Lscalar

.Lvec_aligned:
    /* Main vector loop: 4 doubles per iteration, aligned stores to y */
    .align 16
.Lvec_loop:
    vmovapd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovapd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jne     .Lvec_loop

.Lscalar:
    /* Remainder elements (0..3) */
    andq    $3, %rdi
    je      .Ldone

    .align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .cfi_endproc
    .size   axpy, .-axpy
