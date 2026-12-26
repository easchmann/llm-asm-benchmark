.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # ------------------------------------------------------------
    # Prologue: save callee‑saved registers and align stack
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp                # 16 bytes for alpha/beta + 8 bytes padding (16‑byte align)

    # ------------------------------------------------------------
    # Save alpha and beta (passed in xmm0, xmm1) to stack
    # ------------------------------------------------------------
    vmovsd  %xmm0, (%rsp)            # alpha
    vmovsd  %xmm1, 8(%rsp)           # beta

    # ------------------------------------------------------------
    # Move arguments to non‑volatile registers
    # ------------------------------------------------------------
    movq    %rdi, %r12               # n
    movq    %rsi, %rbx               # A (current row pointer)
    movq    %rdx, %rbp               # B (current row pointer)
    movq    %rcx, %r14               # tmp base
    movq    %r9,  %r15               # y base
    # %r8 already holds x base (caller‑saved, but we don't call anything)

    # Stride in bytes = n * 8
    leaq    (,%r12,8), %r11

    # Outer loop index i = 0
    xorq    %r13, %r13

.Louter_loop:
    # Zero vector accumulators for A·x and B·x
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    # Inner loop index j = 0
    xorq    %rcx, %rcx

    # Vector loop limit = largest multiple of 4 ≤ n
    movq    %r12, %rax
    andq    $-4, %rax

    # --------------------------------------------------------
    # Vectorized inner loop (4 doubles per iteration)
    # --------------------------------------------------------
.Lvec_loop:
    vmovupd (%r8,%rcx,8), %ymm0      # load 4 x elements
    vmovupd (%rbx,%rcx,8), %ymm1     # load 4 A[i] elements
    vmovupd (%rbp,%rcx,8), %ymm2     # load 4 B[i] elements
    vfmadd231pd %ymm1, %ymm0, %ymm4  # sumA += A * x
    vfmadd231pd %ymm2, %ymm0, %ymm5  # sumB += B * x
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec_loop

    # --------------------------------------------------------
    # Reduce 256‑bit accumulators to scalar (low 64 bits of xmm4/xmm5)
    # --------------------------------------------------------
    vextractf128 $1, %ymm4, %xmm0
    vaddpd       %xmm0, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm4

    vextractf128 $1, %ymm5, %xmm0
    vaddpd       %xmm0, %xmm5, %xmm5
    vhaddpd      %xmm5, %xmm5, %xmm5

    # --------------------------------------------------------
    # Scalar remainder loop (handles n % 4 elements)
    # --------------------------------------------------------
.Lscalar_loop:
    cmpq    %r12, %rcx
    jge     .Lend_scalar
    vmovsd  (%r8,%rcx,8), %xmm0
    vmovsd  (%rbx,%rcx,8), %xmm1
    vmovsd  (%rbp,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rcx
    jmp     .Lscalar_loop
.Lend_scalar:

    # --------------------------------------------------------
    # Store tmp[i] and compute y[i] = alpha*tmp[i] + beta*sumB
    # --------------------------------------------------------
    vmovsd  %xmm4, (%r14,%r13,8)     # tmp[i] = sumA

    vmovsd  (%rsp), %xmm0            # alpha
    vmovsd  8(%rsp), %xmm1           # beta
    vmulsd  %xmm4, %xmm0, %xmm0      # alpha * sumA
    vmulsd  %xmm5, %xmm1, %xmm1      # beta * sumB
    vaddsd  %xmm1, %xmm0, %xmm0      # y[i]
    vmovsd  %xmm0, (%r15,%r13,8)

    # --------------------------------------------------------
    # Next outer iteration
    # --------------------------------------------------------
    incq    %r13
    addq    %r11, %rbx               # advance A row pointer by stride
    addq    %r11, %rbp               # advance B row pointer by stride
    cmpq    %r12, %r13
    jl      .Louter_loop

    # --------------------------------------------------------
    # Epilogue
    # --------------------------------------------------------
    vzeroupper                       # avoid AVX‑SSE transition penalty
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
