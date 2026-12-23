#include <sys/asm.h>
/*
 * double dot(long n, const double *x, const double *y)
 * Return the dot product of two double-precision vectors of length n.
 * x86-64 System V ABI: n in %rdi, x in %rsi, y in %rdx.
 * Result in %xmm0.
 */
.section .text
.global dot
.type   dot, @function
.align 16

dot:
    /* Argument registers:
       %rdi = n (signed long)
       %rsi = x (const double*)
       %rdx = y (const double*) */

    /* Quick return for n <= 0 (spec says n>=1, but be safe) */
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Align pointers to 32-byte boundary for AVX aligned loads.
       We will process a scalar prologue until both x and y are aligned. */
    movq    %rsi, %rax
    movq    %rdx, %rcx
    orq     %rax, %rcx
    andq    $31, %rcx
    jz      .Laligned_start       /* both already 32-byte aligned */

    /* Compute number of scalar elements to reach alignment */
    movq    $32, %r8
    subq    %rcx, %r8
    shrq    $3, %r8               /* bytes -> elements (divide by 8) */
    cmpq    %rdi, %r8
    cmovg   %rdi, %r8             /* r8 = min(elements_to_align, n) */
    testq   %r8, %r8
    jz      .Laligned_start

    /* Scalar prologue loop */
    vxorpd  %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xorl    %eax, %eax
.Lscalar_prologue:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %r8, %rax
    jne     .Lscalar_prologue

    subq    %rax, %rdi            /* remaining elements */
    je      .Lhorizontal_sum      /* done if no elements left */
    leaq    (%rsi,%rax,8), %rsi   /* advance pointers */
    leaq    (%rdx,%rax,8), %rdx

.Laligned_start:
    /* At this point both %rsi and %rdx are 32-byte aligned.
       %rdi holds remaining element count (>=0). */

    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* second accumulator for unrolling */

    /* Process 8 elements per iteration (2 ymm registers) */
    movq    %rdi, %rcx
    shrq    $3, %rcx              /* number of 8-element chunks */
    testq   %rcx, %rcx
    jz      .Lremainder

    /* Unroll by 2 for better ILP */
    xorl    %eax, %eax
.Lvec_loop:
    vmovapd (%rsi,%rax,8), %ymm2
    vmovapd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovapd 32(%rsi,%rax,8), %ymm2
    vmovapd 32(%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $8, %rax
    decq    %rcx
    jnz     .Lvec_loop

    /* Combine the two accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Remainder elements (0-7) */
    leaq    (%rsi,%rax,8), %rsi
    leaq    (%rdx,%rax,8), %rdx
    andq    $7, %rdi
    testq   %rdi, %rdi
    jz      .Lhorizontal_sum

.Lremainder:
    /* Scalar epilogue for remaining 1-7 elements */
    xorl    %eax, %eax
.Lscalar_epilogue:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_epilogue

.Lhorizontal_sum:
    /* Horizontal sum of %ymm0 (4 doubles) -> %xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
