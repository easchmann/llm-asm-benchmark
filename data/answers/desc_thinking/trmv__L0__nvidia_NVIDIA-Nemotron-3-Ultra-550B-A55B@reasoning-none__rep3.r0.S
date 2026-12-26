/*
 * trmv - Lower triangular matrix-vector multiply
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * L: n x n row-major matrix (lower triangle including diagonal)
 * x: input vector (n elements)
 * y: output vector (n elements)
 *
 * Computes y[i] = sum_{j=0}^{i} L[i*n+j] * x[j] for i=0..n-1
 *
 * AVX2 implementation with loop unrolling and vectorization
 */

.text
.globl trmv
.type trmv, @function
.align 16
trmv:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = n (long)
    # %rsi = L (const double *)
    # %rdx = x (const double *)
    # %rcx = y (double *)

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # L
    movq    %rdx, %r13        # x
    movq    %rcx, %r12        # y

    testq   %r15, %r15
    jle     .Ldone

    xorq    %rbp, %rbp        # i = 0

.Louter_loop:
    # Check if we can use vectorized inner loop (i >= 3)
    cmpq    $3, %rbp
    jl      .Lscalar_inner

    # Vectorized path for i >= 3
    # Process 4 elements at a time using AVX2
    vxorpd  %ymm0, %ymm0, %ymm0   # Accumulator = 0
    xorq    %rax, %rax            # j = 0

.Lvec_inner_loop:
    # Check remaining iterations
    leaq    4(%rax), %rbx
    cmpq    %rbp, %rbx
    jg      .Lvec_tail

    # Load 4 elements from L row i: L[i*n + j] to L[i*n + j+3]
    # L address: %r14 + (%rbp * %r15 + %rax) * 8
    leaq    (%r14, %rbp, 8), %rdi       # L + i*8 (will scale by n later)
    imulq   %r15, %rdi                  # L + i*n*8
    addq    %rax, %rdi                  # L + (i*n + j)*8
    vmovupd (%rdi), %ymm1               # Load 4 doubles from L

    # Load 4 elements from x: x[j] to x[j+3]
    vmovupd (%r13, %rax, 8), %ymm2      # Load 4 doubles from x

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %rbp, %rax
    jle     .Lvec_inner_loop

.Lvec_tail:
    # Handle remaining elements (j < i) with scalar
    cmpq    %rbp, %rax
    jg      .Lhoriz_sum

.Lscalar_tail:
    # Scalar loop for remaining j
    vmovsd  (%r14, %rbp, 8), %xmm1      # L[i*n] base (wrong, need proper address)
    # Recompute L address properly
    leaq    (%r14, %rbp, 8), %rdi
    imulq   %r15, %rdi
    addq    %rax, %rdi
    leaq    (%r13, %rax, 8), %rsi

.Lscalar_loop:
    cmpq    %rbp, %rax
    jg      .Lhoriz_sum

    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rdi
    addq    $8, %rsi
    incq    %rax
    jmp     .Lscalar_loop

.Lhoriz_sum:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rbp, 8)

    incq    %rbp
    cmpq    %r15, %rbp
    jl      .Louter_loop
    jmp     .Ldone

.Lscalar_inner:
    # Pure scalar for i = 0, 1, 2
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax

.Lscalar_inner_loop:
    # L address: L + (i*n + j)*8
    leaq    (%r14, %rbp, 8), %rdi
    imulq   %r15, %rdi
    addq    %rax, %rdi
    leaq    (%r13, %rax, 8), %rsi

    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    cmpq    %rbp, %rax
    jle     .Lscalar_inner_loop

    vmovsd  %xmm0, (%r12, %rbp, 8)

    incq    %rbp
    cmpq    %r15, %rbp
    jl      .Louter_loop

.Ldone:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
