# jacobi1d — x86-64 (AT&T) AVX2 implementation of 3-point Jacobi over tsteps.
# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Elements 0 and n-1 of both arrays are boundary values and are never written.

    .text
    .p2align 4

    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Requires tsteps >= 1 and n >= 3 (per spec), but guard defensively.
    cmpq    $1, %rdi
    jl      .Lexit
    cmpq    $3, %rsi
    jl      .Lexit

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    vmovsd  .LC_third(%rip), %xmm3   # xmm3 = 1/3 (scalar)
    unpcklpd %xmm3, %xmm3            # xmm3 = (1/3, 1/3)
    vinsertf128 $1, %xmm3, %ymm3, %ymm9   # ymm9 = (1/3) x4

    leaq    -2(%r13), %rax      # rax = n-2  (= number of interior points)

    xorq    %r8, %r8            # r8 = t = 0

.Louter:
    cmpq    %r12, %r8
    jge     .Lexit

    # ----- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 -----
    movq    $1, %r9             # i
    movq    %rax, %r10          # remaining iterations

    cmpq    $4, %r10
    jl      .Lb_scalar

    .p2align 4
.Lb_vec:
    vmovupd -8(%r14,%r9,8), %ymm0   # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd  (%r14,%r9,8), %ymm1    # A[i],   A[i+1], A[i+2], A[i+3]
    vmovupd  8(%r14,%r9,8), %ymm2   # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r9,8)     # B[i..i+3]

    addq    $4, %r9
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Lb_vec

    testq   %r10, %r10
    jz      .La_start

.Lb_scalar:
    movsd   -8(%r14,%r9,8), %xmm0
    addsd   (%r14,%r9,8), %xmm0
    addsd   8(%r14,%r9,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r15,%r9,8)

    addq    $1, %r9
    subq    $1, %r10
    jnz     .Lb_scalar

    # ----- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 -----
.La_start:
    movq    $1, %r9
    movq    %rax, %r10

    cmpq    $4, %r10
    jl      .La_scalar

    .p2align 4
.La_vec:
    vmovupd -8(%r15,%r9,8), %ymm0
    vmovupd  (%r15,%r9,8), %ymm1
    vmovupd  8(%r15,%r9,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r9,8)

    addq    $4, %r9
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .La_vec

    testq   %r10, %r10
    jz      .Lnext_t

.La_scalar:
    movsd   -8(%r15,%r9,8), %xmm0
    addsd   (%r15,%r9,8), %xmm0
    addsd   8(%r15,%r9,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r14,%r9,8)

    addq    $1, %r9
    subq    $1, %r10
    jnz     .La_scalar

.Lnext_t:
    addq    $1, %r8
    jmp     .Louter

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC_third:
    .double 0.3333333333333333333
