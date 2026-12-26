/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n (long, n >= 1)
 *   rsi = x (const double *)
 *   rdx = y (const double *)
 *   result returned in xmm0
 *
 * AVX implementation: four doubles per iteration, four lane-wise
 * accumulators, horizontal reduction, scalar tail (0-3 elements).
 * No AVX-512, no FMA, no function calls, unaligned loads only.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    xorl    %eax, %eax                  /* i = 0                          */
    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* vector_end = n & ~3 (elements) */
    vxorpd  %ymm0, %ymm0, %ymm0         /* 4 accumulator lanes = 0.0      */

    cmpq    %rcx, %rax
    jge     .Lreduce                    /* fewer than 4 elements: skip    */

    .p2align 4
.Lvecloop:
    vmovupd (%rsi,%rax,8), %ymm1        /* x[i..i+3]                      */
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1 /* x[i..i+3] * y[i..i+3]          */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate lane-wise           */
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvecloop

.Lreduce:
    /* sum the 4 lanes of ymm0 into xmm0[63:0] */
    vextractf128 $1, %ymm0, %xmm1       /* upper two lanes                */
    vaddpd  %xmm1, %xmm0, %xmm0         /* lanes 0+2 and 1+3              */
    vunpckhpd %xmm0, %xmm0, %xmm1       /* xmm1 low := xmm0 high          */
    vaddsd  %xmm1, %xmm0, %xmm0         /* full SIMD partial sum          */

    cmpq    %rdi, %rax
    jge     .Ldone                      /* n was a multiple of 4          */

    .p2align 4
.Lscalarloop:
    vmovsd  (%rsi,%rax,8), %xmm1        /* x[i]                           */
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1 /* x[i] * y[i]                    */
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lscalarloop

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
