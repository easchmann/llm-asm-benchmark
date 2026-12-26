    .text
    .globl jacobi1d
    .type jacobi1d, @function

# jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp

    # We need 3 aligned stack areas? Actually just use the stack directly.
    # Reserve space for constant.
    subq    $16, %rsp

    # Some sanity: if n <= 2, nothing to do. But spec says n>=3.

    # Compute m = n - 2  (number of interior elements)
    movq    %rsi, %r8
    subq    $2, %r8          # r8 = m = n - 2
    jle     .Ldone           # if m <= 0 exit (shouldn't happen per spec)

    # constant 1.0/3.0 in xmm7
    movabsq $0x3FD5555555555555, %rax  # 1.0/3.0 = 0.3333333333333333
    # Actually 1/3 = 0x3FD5555555555555 exactly?
    # 1.0/3.0 double repr: 0.33333333333333331482961625624739
    # sign 0, exp 0x3FD, mantissa 0x5555555555555
    # so 0x3FD5555555555555 -> yes.
    movq    %rax, -8(%rbp)
    movsd   -8(%rbp), %xmm7

    # tsteps loop
.Ltloop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in 1..n-2
    # Process with AVX
    movq    %rdx, %r9        # r9 = A pointer
    movq    %rcx, %r10       # r10 = B pointer

    # start index i in r11 = 1
    movq    $1, %r11
    movq    %r8, %r12        # bound = m (i from 1 to i<=m)
    # Actually we want i in [1, m] (since interior i in [1, n-2], m = n-2)

    # If m < 1 skip (should not happen)
    cmpq    $1, %r12
    jl      .Lafter_B

    # Prepare to vectorize: we can do it with 4 doubles at a time.
    # Use ymm for AVX.
    vbroadcastsd %xmm7, %ymm7

    # Compute how many i values: m -> count = m  (i from 1 to m)
    # total = m
    movq    %r12, %rbx
    # We will process 4 in a loop; remainder handled scalar.

.LB_vec:
    cmpq    $4, %rbx
    jl      .LB_scalar

    # We want B[i..i+3] = (A[i-1..i+2] + A[i..i+3] + A[i+1..i+4]) / 3
    # current i in r11
    # Note: careful: r11 is not used as loop counter here. Let me use another var.
    # Let me restructure: use r13 as index counter start=1, and r14 = end = 1+m-1 = m
    # Actually let's set up:
    #   r13 = current i
    #   r14 = end of processing = m
    movq    $1, %r13
    movq    %r12, %r14     # end (inclusive)
    # rbx = remaining count for vector+scalar logic. bug fix needed.
    # Let me rewrite the loop cleanly:

    # Recompute rbx as remaining count
    movq    %r14, %rbx
    subq    %r13, %rbx
    addq    $1, %rbx       # count = end - start + 1

.LB_vec_loop:
    cmpq    $4, %rbx
    jl      .LB_scalar_loop

    # load A[i-1 .. i+2]
    vmovupd (%r9, %r13, 8), %ymm0
    subq    $1, %r13
    vmovupd (%r9, %r13, 8), %ymm1   # A[i-1 .. i+2]
    addq    $1, %r13
    # A[i .. i+3]
    vmovupd (%r9, %r13, 8), %ymm2
    # A[i+1 .. i+4]
    movq    %r13, %rax
    addq    $1, %rax
    vmovupd (%r9, %rax, 8), %ymm3

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm5
    vmulpd  %ymm7, %ymm5, %ymm6

    vmovupd %ymm6, (%r10, %r13, 8)
    addq    $4, %r13
    subq    $4, %rbx
    jmp     .LB_vec_loop

.LB_scalar_loop:
    testq   %rbx, %rbx
    jz      .Lafter_B
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd   (%r9, %r13, 8), %xmm0
    movq    %r13, %rax
    subq    $1, %rax
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    movq    %r13, %rax
    addq    $1, %rax
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r10, %r13, 8)
    addq    $1, %r13
    subq    $1, %rbx
    jmp     .LB_scalar_loop

.Lafter_B:
    # Now A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, m]
    # Same logic with B as source and A as dest.
    movq    %rcx, %r9
    movq    %rdx, %r10

    movq    $1, %r13
    movq    %r12, %r14
    movq    %r14, %rbx
    subq    %r13, %rbx
    addq    $1, %rbx

.LA_vec_loop:
    cmpq    $4, %rbx
    jl      .LA_scalar_loop

    vmovupd (%r9, %r13, 8), %ymm0
    subq    $1, %r13
    vmovupd (%r9, %r13, 8), %ymm1
    addq    $1, %r13
    vmovupd (%r9, %r13, 8), %ymm2
    movq    %r13, %rax
    addq    $1, %rax
    vmovupd (%r9, %rax, 8), %ymm3

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm5
    vmulpd  %ymm7, %ymm5, %ymm6

    vmovupd %ymm6, (%r10, %r13, 8)
    addq    $4, %r13
    subq    $4, %rbx
    jmp     .LA_vec_loop

.LA_scalar_loop:
    testq   %rbx, %rbx
    jz      .LAfter_A
    movsd   (%r9, %r13, 8), %xmm0
    movq    %r13, %rax
    subq    $1, %rax
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    movq    %r13, %rax
    addq    $1, %rax
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r10, %r13, 8)
    addq    $1, %r13
    subq    $1, %rbx
    jmp     .LA_scalar_loop

.LAfter_A:
    # Decrement tsteps
    decq    %rdi
    jg      .Ltloop

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
