    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # We will use:
    # rbx = n
    # r12 = x1 pointer
    # r13 = x2 pointer
    # r14 = y_1 pointer
    # r15 = y_2 pointer
    # r10 = A pointer (reuse r10)
    # r11 = loop counters

    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8, %r15           # y_2
    movq    %r9, %r10           # A

    # If n == 0, return
    testq   %rbx, %rbx
    jz      .Ldone

    # Process one row at a time: i = 0 .. n-1
    xorl    %eax, %eax          # i = 0

.Lrow_loop:
    # For row i:
    #   acc1 = sum_{j} A[i*n + j] * y_1[j]
    #   acc2 = sum_{j} A[j*n + i] * y_2[j]  (column i)
    # We will compute these in parallel using AVX.

    vxorpd  %ymm0, %ymm0, %ymm0   # acc1 (vector of 4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # acc2

    movq    $0, %rcx               # j = 0

.Linner_loop:
    # Load y_1[j..j+3] and y_2[j..j+3]
    vmovupd (%r14,%rcx,8), %ymm2   # y_1[j..j+3]
    vmovupd (%r15,%rcx,8), %ymm3   # y_2[j..j+3]

    # For acc1: need A[i*n + j] * y_1[j]
    movq    %rax, %rdx             # i
    imulq   %rbx, %rdx             # i*n
    addq    %rcx, %rdx             # i*n + j
    vmovupd (%r10,%rdx,8), %ymm4   # A[i*n + j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm5    # A*y1
    vaddpd  %ymm5, %ymm0, %ymm0    # acc1 += ...

    # For acc2: need A[j*n + i] * y_2[j]
    movq    %rcx, %rdx             # j
    imulq   %rbx, %rdx             # j*n
    addq    %rax, %rdx             # j*n + i
    vmovupd (%r10,%rdx,8), %ymm6   # A[j*n + i .. i+3]  (but only first element of each 4?) 
    # Note: we need only the scalar A[j*n + i] for each j. This vector approach is tricky.
    # Instead, we'll do scalar accumulation for acc2.
    # So for now, we only vectorize acc1, and handle acc2 scalar later.

    # Since acc2 is not easily vectorized (due to stride), we'll skip vector for acc2.
    # We'll just do scalar for both to keep it simple and correct.

    # Reset and do scalar loops for both.
    # Let's change strategy: scalar loops.

    vzeroall

    # Fall back to scalar code for clarity and correctness.

    # Scalar implementation:
    movq    $0, %rcx               # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0    # acc1 scalar
    vxorpd  %xmm1, %xmm1, %xmm1    # acc2 scalar

.Lscalar_loop:
    # acc1 += A[i*n + j] * y_1[j]
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    addq    %rcx, %rdx
    vmovsd  (%r10,%rdx,8), %xmm2   # A[i*n + j]
    vmovsd  (%r14,%rcx,8), %xmm3   # y_1[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # acc2 += A[j*n + i] * y_2[j]
    movq    %rcx, %rdx
    imulq   %rbx, %rdx
    addq    %rax, %rdx
    vmovsd  (%r10,%rdx,8), %xmm4   # A[j*n + i]
    vmovsd  (%r15,%rcx,8), %xmm5   # y_2[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lscalar_loop

    # Update x1[i] and x2[i]
    vmovsd  (%r12,%rax,8), %xmm6
    vaddsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12,%rax,8)

    vmovsd  (%r13,%rax,8), %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rax,8)

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
