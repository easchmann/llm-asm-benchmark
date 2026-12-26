/* axpy: y[i] = a * x[i] + y[i], for 0 <= i < n
 *
 * GNU as (AT&T syntax), x86-64 Linux, System V calling convention.
 * Arguments: n  (long)            -> RDI
 *            a  (double)          -> XMM0
 *            x  (const double*)   -> RSI
 *            y  (double*)         -> RDX
 *
 * Uses AVX for the 4-double vector loop and SSE2 for the scalar tail.
 * Only ymm state touched means VZEROUPPER before returning.
 */

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    /* whole = n & ~3  (number of elements handled by full vectors) */
    movq    %rdi, %rcx
    andq    $-4, %rcx
    shrq    $2, %rcx            /* RCX = number of full 4-double chunks */

    /* Broadcast scalar a into all 4 lanes of YMM1.
       VMOVDDUP is an AVX (not AVX2) instruction and replicates the
       low 64 bits of XMM0 into both 128-bit lanes of YMM1. */
    vmovddup %xmm0, %ymm1

    /* If there are no full chunks, skip straight to the scalar tail. */
    testq   %rcx, %rcx
    je      .Lscalar

.Lloop:
    /* Load 4 doubles of x, multiply by a */
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Load 4 doubles of y, add product */
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    /* Store result back to y */
    vmovupd %ymm3, (%rdx)
    /* Advance pointers by 32 bytes, count down */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop

.Lscalar:
    /* The vector loop has advanced RSI/RDX to x[whole] / y[whole],
       where whole = 4 * floor(n/4).  Handle the remaining
       n & 3 elements with scalar SSE2, walking both pointers
       forward by 8 bytes per element.  RAX = remaining count. */
    movq    %rdi, %rax
    andq    $3, %rax

.Ltail:
    testq   %rax, %rax
    je      .Ldone
    movsd   (%rsi), %xmm2           /* x[i]        */
    mulsd   %xmm0, %xmm2            /* a * x[i]    */
    addsd   (%rdx), %xmm2           /* + y[i]      */
    movsd   %xmm2, (%rdx)           /* store y[i]  */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
