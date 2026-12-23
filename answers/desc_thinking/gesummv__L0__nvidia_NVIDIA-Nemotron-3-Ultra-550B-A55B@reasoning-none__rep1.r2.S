.text
.global gesummv
.type gesummv, @function

gesummv:
    # Input registers per System V AMD64 ABI:
    # RDI = n (long)
    # XMM0 = alpha (double)
    # XMM1 = beta (double)
    # RSI = A (const double*)
    # RDX = B (const double*)
    # RCX = tmp (double*)
    # R8  = x (const double*)
    # R9  = y (double*)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy parameters to callee-saved registers
    movq    %rdi, %rbp        # n
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # B
    movq    %rcx, %r14        # tmp
    movq    %r8,  %r15        # x
    # y is in %r9, keep in %r9

    # Broadcast alpha and beta to YMM registers
    vinsertf128 $1, %xmm0, %ymm0, %ymm2   # ymm2 = [alpha, alpha, alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm1, %ymm3   # ymm3 = [beta, beta, beta, beta]

    xorq    %rax, %rax        # i = 0

.loop_i:
    cmpq    %rbp, %rax
    jge     .end_loop_i

    # Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0   # sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # sumB = 0

    xorq    %rdx, %rdx        # j = 0

.loop_j_vec:
    # Check if at least 4 elements remain
    leaq    4(%rdx), %rsi
    cmpq    %rbp, %rsi
    jg      .loop_j_scalar

    # Load 4 elements of x
    vmovupd (%r15,%rdx,8), %ymm4      # x[j:j+3]

    # Load row i of A (4 elements)
    leaq    (%r12,%rax,8), %rsi       # A + i*n
    vmovupd (%rsi,%rdx,8), %ymm5      # A[i*n + j : j+3]

    # Load row i of B (4 elements)
    leaq    (%r13,%rax,8), %rsi       # B + i*n
    vmovupd (%rsi,%rdx,8), %ymm6      # B[i*n + j : j+3]

    # Fused multiply-add: sumA += A * x
    vfmadd231pd %ymm4, %ymm5, %ymm0
    # sumB += B * x
    vfmadd231pd %ymm4, %ymm6, %ymm1

    addq    $4, %rdx
    jmp     .loop_j_vec

.loop_j_scalar:
    # Scalar remainder loop
    cmpq    %rbp, %rdx
    jge     .end_loop_j

    # Load scalar x[j]
    vmovsd  (%r15,%rdx,8), %xmm4

    # Load A[i*n + j]
    leaq    (%r12,%rax,8), %rsi
    vmovsd  (%rsi,%rdx,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0   # sumA[0] += A * x

    # Load B[i*n + j]
    leaq    (%r13,%rax,8), %rsi
    vmovsd  (%rsi,%rdx,8), %xmm6
    vfmadd231sd %xmm4, %xmm6, %xmm1   # sumB[0] += B * x

    incq    %rdx
    jmp     .loop_j_scalar

.end_loop_j:
    # Horizontal sum of ymm0 (sumA) -> xmm0[0]
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # Horizontal sum of ymm1 (sumB) -> xmm1[0]
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1

    # Compute y[i] = alpha * sumA + beta * sumB
    # alpha is in xmm0 (low 64 bits of ymm2), beta in xmm1 (low 64 bits of ymm3)
    vmulsd  %xmm0, %xmm2, %xmm4       # alpha * sumA (sumA in xmm0)
    vmulsd  %xmm1, %xmm3, %xmm5       # beta * sumB  (sumB in xmm1)
    vaddsd  %xmm5, %xmm4, %xmm4       # y[i]

    # Store tmp[i] = sumA
    vmovsd  %xmm0, (%r14,%rax,8)
    # Store y[i]
    vmovsd  %xmm4, (%r9,%rax,8)

    incq    %rax
    jmp     .loop_i

.end_loop_i:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
