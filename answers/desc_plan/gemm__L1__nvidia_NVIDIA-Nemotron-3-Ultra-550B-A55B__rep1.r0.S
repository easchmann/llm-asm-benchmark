.section .text
.global gemm
.type gemm, @function

gemm:
    # ============================================================
    # Prologue: save callee-saved registers
    # ============================================================
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ============================================================
    # Move arguments to callee-saved registers and compute strides
    # ============================================================
    movq    %rcx, %rbx          # RBX = C base address
    movq    %r9,  %rbp          # RBP = B base address
    movq    %r8,  %r15          # R15 = A base address
    movq    %rdi, %r12          # R12 = ni
    movq    %rsi, %r13          # R13 = nj
    movq    %rdx, %r14          # R14 = nk

    # R10 = stride_C = nj * 8 (bytes per row of C and B)
    movq    %r13, %r10
    shlq    $3, %r10

    # R11 = stride_A = nk * 8 (bytes per row of A)
    movq    %r14, %r11
    shlq    $3, %r11

    # Broadcast alpha and beta to full YMM vectors
    vbroadcastsd %xmm0, %ymm0   # YMM0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm1   # YMM1 = beta  (4 copies)

    # ============================================================
    # Beta scaling: C = beta * C
    # ============================================================
    xorq    %rax, %rax          # i = 0
.beta_loop_i:
    # RSI = C + i * stride_C
    movq    %rax, %rsi
    imulq   %r10, %rsi
    addq    %rbx, %rsi

    xorq    %rdx, %rdx          # j = 0
.beta_loop_j_vec:
    # Check if j+4 <= nj
    leaq    4(%rdx), %r9
    cmpq    %r13, %r9
    jg      .beta_loop_j_scalar

    # Vector: load 4 doubles, multiply by beta, store
    vmovupd (%rsi,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .beta_loop_j_vec

.beta_loop_j_scalar:
    cmpq    %r13, %rdx
    jge     .beta_next_i

    # Scalar: load 1 double, mulsd by beta, store
    vmovsd  (%rsi,%rdx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .beta_loop_j_scalar

.beta_next_i:
    incq    %rax
    cmpq    %r12, %rax
    jl      .beta_loop_i

    # ============================================================
    # Main GEMM: C += alpha * A * B
    # ============================================================
    xorq    %rax, %rax          # i = 0
.main_loop_i:
    # RSI = C + i * stride_C
    movq    %rax, %rsi
    imulq   %r10, %rsi
    addq    %rbx, %rsi

    # R8 = A + i * stride_A
    movq    %rax, %r8
    imulq   %r11, %r8
    addq    %r15, %r8

    xorq    %rcx, %rcx          # k = 0
.main_loop_k:
    # Broadcast A[i][k] to YMM2, then multiply by alpha
    vbroadcastsd (%r8,%rcx,8), %ymm2
    vmulpd       %ymm0, %ymm2, %ymm2     # YMM2 = alpha * A[i][k]

    # RDI = B + k * stride_C
    movq    %rcx, %rdi
    imulq   %r10, %rdi
    addq    %rbp, %rdi

    xorq    %rdx, %rdx          # j = 0
.main_loop_j_vec:
    # Check if j+4 <= nj
    leaq    4(%rdx), %r9
    cmpq    %r13, %r9
    jg      .main_loop_j_scalar

    # Vector: B[k][j:j+4] * alpha*A[i][k] + C[i][j:j+4]
    vmovupd (%rdi,%rdx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rsi,%rdx,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .main_loop_j_vec

.main_loop_j_scalar:
    cmpq    %r13, %rdx
    jge     .main_next_k

    # Scalar: B[k][j] * alpha*A[i][k] + C[i][j]
    vmovsd  (%rdi,%rdx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rsi,%rdx,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .main_loop_j_scalar

.main_next_k:
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .main_loop_k

.main_next_i:
    incq    %rax
    cmpq    %r12, %rax
    jl      .main_loop_i

    # ============================================================
    # Epilogue
    # ============================================================
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
