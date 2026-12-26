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
 * AVX2 implementation with vectorized x access
 */

.text
.globl trmv
.type trmv, @function
.align 16
trmv:
    # Prologue - save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = n (long)
    # %rsi = L (const double *)
    # %rdx = x (const double *)
    # %rcx = y (double *)

    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r14        # r14 = L
    movq    %rdx, %r13        # r13 = x
    movq    %rcx, %r12        # r12 = y

    testq   %r15, %r15
    jle     .Ldone

    xorq    %rbp, %rbp        # rbp = i = 0

.Louter_loop:
    # Address of L[i*n] = L + i*n*8
    movq    %rbp, %rax
    imulq   %r15, %rax        # rax = i * n
    leaq    (%r14, %rax, 8), %rdi   # rdi = &L[i*n]

    # Check if we can vectorize (i >= 3, meaning at least 4 elements)
    cmpq    $3, %rbp
    jl      .Lscalar_inner

    # Vectorized inner loop for i >= 3
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = accumulator (4 doubles)
    xorq    %rax, %rax            # rax = j = 0

.Lvec_loop:
    # Check if we have 4 elements remaining (j+3 <= i)
    leaq    3(%rax), %rbx
    cmpq    %rbp, %rbx
    jg      .Lvec_tail

    # Load 4 elements from x[j..j+3]
    vmovupd (%r13, %rax, 8), %ymm1   # ymm1 = x[j], x[j+1], x[j+2], x[j+3]

    # Load 4 elements from L[i*n + j .. i*n + j+3]
    vmovupd (%rdi, %rax, 8), %ymm2   # ymm2 = L[i*n+j], L[i*n+j+1], L[i*n+j+2], L[i*n+j+3]

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_tail:
    # Handle remaining elements (j <= i)
    cmpq    %rbp, %rax
    jg      .Lhsum_store

.Lscalar_tail:
    # Scalar loop for remaining j
    leaq    (%r13, %rax, 8), %rsi    # rsi = &x[j]
    leaq    (%rdi, %rax, 8), %rdx    # rdx = &L[i*n+j]

.Lscalar_loop:
    cmpq    %rbp, %rax
    jg      .Lhsum_store

    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    incq    %rax
    jmp     .Lscalar_loop

.Lhsum_store:
    # Horizontal sum of ymm0 (4 doubles -> 1 double)
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = lower 2 + upper 2
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum of all 4
    vmovsd  %xmm0, (%r12, %rbp, 8)   # y[i] = result

    incq    %rbp
    cmpq    %r15, %rbp
    jl      .Louter_loop
    jmp     .Ldone

.Lscalar_inner:
    # Pure scalar for i = 0, 1, 2
    vxorpd  %xmm0, %xmm0, %xmm0      # xmm0 = accumulator
    xorq    %rax, %rax               # rax = j = 0

.Lscalar_inner_loop:
    # L address: L + (i*n + j)*8
    leaq    (%rdi, %rax, 8), %rdx    # rdx = &L[i*n+j]
    leaq    (%r13, %rax, 8), %rsi    # rsi = &x[j]

    vmovsd  (%rdx), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    cmpq    %rbp, %rax
    jle     .Lscalar_inner_loop

    vmovsd  %xmm0, (%r12, %rbp, 8)   # y[i] = result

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
