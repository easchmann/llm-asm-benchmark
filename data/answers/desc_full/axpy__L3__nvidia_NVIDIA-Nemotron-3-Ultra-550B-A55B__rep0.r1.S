.section .text
.globl axpy
.type axpy, @function
axpy:
    /* Arguments:
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (const double *)
     *   RDX = y (double *)
     */

    /* Broadcast scalar 'a' to all lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Main loop: process 16 elements (4 YMM registers) per iteration */
    movq    %rdi, %rcx        /* Copy n to RCX for loop counter */
    shrq    $4, %rcx          /* RCX = n / 16 */
    je      .Lremainder16     /* Jump if n < 16 */

.Lmain_loop:
    /* Load 4 vectors from x (128 bytes) */
    vmovupd 0(%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd 64(%rsi), %ymm3
    vmovupd 96(%rsi), %ymm4

    /* Load 4 vectors from y */
    vmovupd 0(%rdx), %ymm5
    vmovupd 32(%rdx), %ymm6
    vmovupd 64(%rdx), %ymm7
    vmovupd 96(%rdx), %ymm8

    /* FMA: y = a*x + y -> result in ymm1..ymm4 (overwriting x loads) */
    /* vfmadd231pd src1, src2, dest  =>  dest = src1 * dest + src2 */
    /* src1 = a (ymm0), dest = x (ymm1..4), src2 = y (ymm5..8) */
    vfmadd231pd %ymm0, %ymm5, %ymm1
    vfmadd231pd %ymm0, %ymm6, %ymm2
    vfmadd231pd %ymm0, %ymm7, %ymm3
    vfmadd231pd %ymm0, %ymm8, %ymm4

    /* Store results to y */
    vmovupd %ymm1, 0(%rdx)
    vmovupd %ymm2, 32(%rdx)
    vmovupd %ymm3, 64(%rdx)
    vmovupd %ymm4, 96(%rdx)

    /* Advance pointers */
    addq    $128, %rsi
    addq    $128, %rdx

    /* Decrement counter and loop */
    decq    %rcx
    jne     .Lmain_loop

.Lremainder16:
    /* Handle remaining 0-15 elements using original n in RDI */
    andq    $15, %rdi         /* RDI = n % 16 */
    je      .Ldone

.Lremainder4_loop:
    /* Process 4 elements (1 YMM) */
    cmpq    $4, %rdi
    jl      .Lremainder2_loop

    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lremainder4_loop

.Lremainder2_loop:
    /* Process 2 elements (1 XMM) */
    cmpq    $2, %rdi
    jl      .Lremainder1_loop

    vmovupd (%rsi), %xmm1
    vmovupd (%rdx), %xmm5
    vfmadd231pd %xmm0, %xmm5, %xmm1
    vmovupd %xmm1, (%rdx)

    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    jmp     .Lremainder2_loop

.Lremainder1_loop:
    /* Process 1 element (scalar) */
    cmpq    $1, %rdi
    jl      .Ldone

    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

.Ldone:
    /* Clean up upper YMM state for ABI compliance */
    vzeroupper
    ret

.size axpy, .-axpy
