/*
 * axpy - compute y = a*x + y for double vectors
 * 
 * void axpy(long n, double a, const double *x, double *y)
 * 
 * x86-64 System V ABI:
 *   RDI = n
 *   XMM0 = a
 *   RSI = x
 *   RDX = y
 */

.section .text
.global axpy
.type axpy, @function
axpy:
    /* Broadcast scalar 'a' to all four lanes of YMM0 */
    vbroadcastsd    %xmm0, %ymm0          # ymm0 = [a, a, a, a]

    /* Vector loop counter: n / 4 */
    movq    %rdi, %rcx
    shrq    $2, %rcx                      # rcx = n >> 2
    testq   %rcx, %rcx
    jz      .Lremainder                   # skip vector loop if n < 4

.Lvector_loop:
    /* Load 4 doubles from x (unaligned) */
    vmovupd (%rsi), %ymm1
    /* Load 4 doubles from y (unaligned) */
    vmovupd (%rdx), %ymm2
    /* Fused multiply-add: ymm2 = ymm1 * ymm0 + ymm2 */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    /* Store 4 doubles to y */
    vmovupd %ymm2, (%rdx)

    /* Advance pointers by 4 * 8 = 32 bytes */
    addq    $32, %rsi
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    /* Compute remainder: n % 4 */
    movq    %rdi, %rax
    andq    $3, %rax                      # rax = n & 3
    testq   %rax, %rax
    jz      .Ldone                        # no remainder elements

.Lscalar_loop:
    /* Load one double from x */
    vmovsd  (%rsi), %xmm1
    /* Load one double from y */
    vmovsd  (%rdx), %xmm2
    /* Multiply x by a (scalar a still in xmm0) */
    vmulsd  %xmm0, %xmm1, %xmm1
    /* Add to y */
    vaddsd  %xmm1, %xmm2, %xmm2
    /* Store result to y */
    vmovsd  %xmm2, (%rdx)

    /* Advance pointers by 8 bytes */
    addq    $8, %rsi
    addq    $8, %rdx

    decq    %rax
    jnz     .Lscalar_loop

.Ldone:
    /* Clear upper YMM state for SSE compatibility */
    vzeroupper
    ret

.size axpy, .-axpy
