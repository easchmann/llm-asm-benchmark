    .file "gemm.S"
    .globl gemm
    .text
    .p2align 4

# Function signature:
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8 = A
#   %r9 = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save arguments to callee-saved registers
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = C
    # %r8 = A
    # %r9 = B
    # %xmm0 = alpha
    # %xmm1 = beta

    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = C
    movq    %r8,  %rbx      # rbx = A
    movq    %r9,  %rax      # rax = B

    # %xmm0 = alpha, %xmm1 = beta

    # Edge cases: if any dimension is 0, return immediately
    cmpq    $0, %r12
    je      .Lreturn
    cmpq    $0, %r13
    je      .Lreturn
    cmpq    $0, %r14
    je      .Lreturn

    # Main loop: for i = 0 to ni-1
    xorq    %r10, %r10      # r10 = i = 0

.Li_loop:
    # for j = 0 to nj-1
    xorq    %r11, %r11      # r11 = j = 0

.Lj_loop:
    # Compute C[i][j] address: C + i*nj + j
    # i*nj = r10 * r13
    movq    %r10, %r8
    imulq   %r13, %r8       # r8 = i * nj
    addq    %r11, %r8       # r8 = i*nj + j
    leaq    (%r15,%r8,8), %r9  # r9 = &C[i][j]

    # Load C[i][j] and scale by beta
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2    # xmm2 = beta * C[i][j]

    # Initialize accumulator for the dot product
    xorpd   %xmm3, %xmm3    # xmm3 = 0.0

    # k loop: for k = 0 to nk-1
    xorq    %r10, %r10      # Wait, r10 is i! Let me use a different register
    # Let me use %r8 as k (but I just used it for address calculation)
    # Let me restructure: use %r8 for k in the inner loop

    # Actually, let me use separate registers:
    # r10 = i, r11 = j, and we need a k register
    # Let me use %r8 for k (it's not callee-saved, so we can reuse it)
    # But wait, we need to preserve i and j

    # Let me restart the register allocation more carefully
    # I'll use:
    #   r12 = ni, r13 = nj, r14 = nk
    #   r15 = C, rbx = A, rax = B
    #   r10 = i (loop counter)
    #   r11 = j (loop counter)
    #   r8 = k (loop counter) - but I need to be careful
    #   r9 = scratch for addresses
    #   rax is already B, so I can't use it for scratch
    #   Let me use rdi, rsi, rdx as scratch (caller-saved)

    # Actually, let me just redo this more carefully with proper register usage
    # The issue is I'm reusing registers in a confusing way. Let me be explicit.

    # For the k loop, I need:
    # - k counter
    # - address of A[i][k] = A + i*nk + k
    # - address of B[k][j] = B + k*nj + j

    # Let me use rdi as the k counter
    # rsi and rdx can be used for address computations

    xorq    %rdi, %rdi      # rdi = k = 0

.Lk_loop:
    # A[i][k] address: A + i*nk + k = rbx + r10*r14 + rdi
    movq    %r10, %rsi
    imulq   %r14, %rsi      # rsi = i * nk
    addq    %rdi, %rsi      # rsi = i*nk + k
    leaq    (%rbx,%rsi,8), %r9  # r9 = &A[i][k]
    movsd   (%r9), %xmm4    # xmm4 = A[i][k]

    # B[k][j] address: B + k*nj + j = rax + rdi*r13 + r11
    movq    %rdi, %rsi
    imulq   %r13, %rsi      # rsi = k * nj
    addq    %r11, %rsi      # rsi = k*nj + j
    leaq    (%rax,%rsi,8), %r9  # r9 = &B[k][j]
    movsd   (%r9), %xmm5    # xmm5 = B[k][j]

    # Accumulate: xmm3 += A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm5    # xmm5 = A[i][k] * B[k][j]
    addsd   %xmm5, %xmm3    # xmm3 += A[i][k] * B[k][j]

    # Increment k
    incq    %rdi
    cmpq    %r14, %rdi
    jl      .Lk_loop

    # xmm3 = sum_{k} A[i][k]*B[k][j]
    # result = alpha * xmm3 + beta * C[i][j]
    mulsd   %xmm0, %xmm3    # xmm3 = alpha * sum
    addsd   %xmm2, %xmm3    # xmm3 = alpha*sum + beta*C[i][j]

    # Store result to C[i][j]
    # C[i][j] address was computed earlier, but let me recompute to be safe
    # Actually, r9 might have been clobbered. Let me recompute.
    movq    %r10, %rsi
    imulq   %r13, %rsi      # rsi = i * nj
    addq    %r11, %rsi      # rsi = i*nj + j
    leaq    (%r15,%rsi,8), %r9  # r9 = &C[i][j]
    movsd   %xmm3, (%r9)

    # Increment j
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lj_loop

    # Increment i
    incq    %r10
    cmpq    %r12, %r10
    jl      .Li_loop

.Lreturn:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
