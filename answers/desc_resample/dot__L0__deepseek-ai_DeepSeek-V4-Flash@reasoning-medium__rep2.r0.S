/* dot.s - dot product of two double arrays */
    .text
    .globl dot
    .type dot, @function

dot:
    /* Initialize scalar accumulator to 0 (used for final result) */
    vxorpd %xmm0, %xmm0, %xmm0

    movq    %rdi, %rcx              /* rcx = n */
    cmpq    $4, %rcx
    jl      .Lscalar_start          /* if n < 4, handle scalar only */

    /* Vector part: process 4 elements per iteration */
    movq    %rcx, %rax              /* rax = n */
    andq    $-4, %rax               /* rax = n & ~3 (multiple of 4) */
    subq    %rax, %rcx              /* rcx = n % 4 (remainder) */
    shrq    $2, %rax                /* rax = n/4 (number of vector iterations) */

    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0 */

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvector_loop

    /* Reduce ymm0 to scalar (sum of 4 lanes) */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [low0+high0, low1+high1] */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 = [high, high] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* low = low+high, result in low double */

    /* Remainder: rcx elements left, rsi/rdx point to next */
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop
    jmp     .Ldone

.Lscalar_start:
    testq   %rcx, %rcx
    jz      .Ldone
    jmp     .Lscalar_loop

.Ldone:
    ret

    .size dot, .-dot
