.section .text
.globl gesummv
.type gesummv, @function

gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment per calling convention:
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = B, RCX = tmp (unused), R8 = x, R9 = y

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = A
    movq    %rdx, %r13          # r13 = B
    movq    %r8,  %r14          # r14 = x
    movq    %r9,  %r15          # r15 = y

    vmovsd  %xmm0, %xmm4        # xmm4 = alpha (scalar)
    vmovsd  %xmm1, %xmm5        # xmm5 = beta  (scalar)

    # Compute row stride in bytes: n * 8
    leaq    (%rbx,%rbx,3), %rdi # rdi = n * 4
    shlq    $1, %rdi            # rdi = n * 8 (row_stride)

    # ============================================================
    # Pass 1: y = alpha * (A * x)
    # ============================================================
    xorq    %rbp, %rbp          # row index i = 0
    movq    %r12, %rsi          # rsi = current row pointer (A)

.row_loop_A:
    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator

    movq    %rbx, %rdx
    andq    $-4, %rdx           # rdx = largest multiple of 4 <= n
    xorq    %rax, %rax          # column index j = 0

.inner_vec_A:
    vmovupd (%rsi,%rax,8), %ymm1        # load 4 elements of A[i, j:j+4]
    vmovupd (%r14,%rax,8), %ymm2        # load 4 elements of x[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3         # multiply
    vaddpd  %ymm3, %ymm0, %ymm0         # accumulate
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .inner_vec_A

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0    # dot product in low 64 bits of xmm0

    # Scalar remainder loop
.rem_loop_A:
    cmpq    %rbx, %rax
    jge     .rem_done_A
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .rem_loop_A
.rem_done_A:

    vmulsd  %xmm4, %xmm0, %xmm0         # scale by alpha
    vmovsd  %xmm0, (%r15,%rbp,8)        # store y[i]

    addq    %rdi, %rsi                  # advance to next row of A
    incq    %rbp
    cmpq    %rbx, %rbp
    jl      .row_loop_A

    # ============================================================
    # Pass 2: y += beta * (B * x)
    # ============================================================
    xorq    %rbp, %rbp          # row index i = 0
    movq    %r13, %rsi          # rsi = current row pointer (B)

.row_loop_B:
    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator

    movq    %rbx, %rdx
    andq    $-4, %rdx           # rdx = largest multiple of 4 <= n
    xorq    %rax, %rax          # column index j = 0

.inner_vec_B:
    vmovupd (%rsi,%rax,8), %ymm1        # load 4 elements of B[i, j:j+4]
    vmovupd (%r14,%rax,8), %ymm2        # load 4 elements of x[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3         # multiply
    vaddpd  %ymm3, %ymm0, %ymm0         # accumulate
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .inner_vec_B

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0    # dot product in low 64 bits of xmm0

    # Scalar remainder loop
.rem_loop_B:
    cmpq    %rbx, %rax
    jge     .rem_done_B
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .rem_loop_B
.rem_done_B:

    vmulsd  %xmm5, %xmm0, %xmm0         # scale by beta
    vmovsd  (%r15,%rbp,8), %xmm1        # load current y[i]
    vaddsd  %xmm1, %xmm0, %xmm0         # accumulate
    vmovsd  %xmm0, (%r15,%rbp,8)        # store updated y[i]

    addq    %rdi, %rsi                  # advance to next row of B
    incq    %rbp
    cmpq    %rbx, %rbp
    jl      .row_loop_B

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
