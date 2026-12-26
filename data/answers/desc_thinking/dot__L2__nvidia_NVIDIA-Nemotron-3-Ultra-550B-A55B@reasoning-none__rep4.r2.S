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
    je      .Lhorizontal_sum_xmm  /* done if no elements left */
    leaq    (%rsi,%rax,8), %rsi   /* advance pointers */
    leaq    (%rdx,%rax,8), %rdx

.Laligned_start:
    /* At this point both %rsi and %rdx are 32-byte aligned.
       %rdi holds remaining element count (>=0). */

    /* Check if we already have a scalar accumulator in %xmm0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* vector accumulator = 0 */

    /* Process 4 elements per iteration (1 ymm register) */
    movq    %rdi, %rcx
    shrq    $2, %rcx              /* number of 4-element chunks */
    testq   %rcx, %rcx
    jz      .Lremainder

    xorl    %eax, %eax
.Lvec_loop:
    vmovapd (%rsi,%rax,8), %ymm2
    vmovapd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    decq    %rcx
    jnz     .Lvec_loop

    /* Horizontal sum of vector accumulator %ymm1 -> %xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Add vector sum to scalar accumulator (%xmm0) */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Remainder elements (0-3) */
    leaq    (%rsi,%rax,8), %rsi
    leaq    (%rdx,%rax,8), %rdx
    andq    $3, %rdi
    testq   %rdi, %rdi
    jz      .Ldone

.Lremainder:
    /* Scalar epilogue for remaining 1-3 elements */
    xorl    %eax, %eax
.Lscalar_epilogue:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_epilogue

.Ldone:
    ret

.Lhorizontal_sum_xmm:
    /* Horizontal sum for when we only did scalar prologue and finished.
       %xmm0 already contains the sum. */
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
