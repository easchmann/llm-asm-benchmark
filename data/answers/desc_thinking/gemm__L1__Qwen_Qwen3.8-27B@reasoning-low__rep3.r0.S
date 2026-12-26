    .globl gemm
    .type gemm, @function
    .text

gemm:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save arguments (System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, r9=C, [rsp+8]=A, [rsp+16]=B)
    mov    %rdi, %r12         # r12 = ni
    mov    %rsi, %r13         # r13 = nj
    mov    %rdx, %r14         # r14 = nk
    mov    %r9,  %r15         # r15 = C
    mov    48(%rsp), %r11     # r11 = A
    mov    56(%rsp), %r10     # r10 = B
    movsd  %xmm0, %xmm6       # xmm6 = alpha
    movsd  %xmm1, %xmm7       # xmm7 = beta

    # Pre-broadcast beta for the scaling step
    vpbroadcastq %xmm7, %ymm5  # ymm5 = [beta, beta, beta, beta]

    xor    %eax, %eax          # i = 0

.Li_loop:
    # c_row = C + i * nj * 8
    mov    %r13, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    lea    (%r15, %rdx), %r9    # r9 = c_row pointer

    # a_row = A + i * nk * 8
    mov    %r14, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    lea    (%r11, %rdx), %r8    # r8 = a_row pointer

    # ===== Scale C row by beta =====
    mov    %r9, %rdi             # rdi = C row pointer (advances)
    mov    %r13, %rdx
    shr    $2, %rdx              # rdx = nj / 4

.Lscale_vec:
    test   %rdx, %rdx
    je     .Lscale_scalar
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add    $32, %rdi
    dec    %rdx
    jmp    .Lscale_vec

.Lscale_scalar:
    mov    %r13, %rdx
    and    $3, %rdx              # rdx = nj % 4
.Lscale_scalar_loop:
    test   %rdx, %rdx
    je     .Lk_loop_start
    vmulsd  %xmm7, (%rdi), %xmm0
    vmovsd  %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rdx
    jmp    .Lscale_scalar_loop

    # ===== K loop =====
.Lk_loop_start:
    xor    %ebx, %ebx            # k = 0

.Lk_loop:
    # scale = alpha * A[i][k]
    mov    %rbx, %rdx
    movsd  (%r8, %rdx, 8), %xmm0  # A[i][k]
    vmulsd %xmm6, %xmm0, %xmm0    # alpha * A[i][k]
    vpbroadcastq %xmm0, %ymm0     # ymm0 = broadcast(scale)

    # b_row = B + k * nj * 8
    mov    %r13, %rdx
    imul   %rbx, %rdx
    shl    $3, %rdx
    lea    (%r10, %rdx), %rsi     # rsi = B row k pointer

    # Pointers for j loop
    mov    %r9, %rdi              # rdi = C row pointer

    # Vector j loop (4 doubles at a time)
    mov    %r13, %rdx
    shr    $2, %rdx               # rdx = nj / 4

.Lk_j_vec:
    test   %rdx, %rdx
    je     .Lk_j_scalar
    vmovupd (%rsi), %ymm1         # B[k][j .. j+3]
    vmulpd  %ymm0, %ymm1, %ymm1  # *= scale
    vaddpd  (%rdi), %ymm1, %ymm1 # += C[i][j .. j+3]
    vmovupd %ymm1, (%rdi)
    add    $32, %rdi
    add    $32, %rsi
    dec    %rdx
    jmp    .Lk_j_vec

.Lk_j_scalar:
    mov    %r13, %rdx
    and    $3, %rdx               # rdx = nj % 4
.Lk_j_scalar_loop:
    test   %rdx, %rdx
    je     .Lk_next
    vmulsd  (%rsi), %xmm1, %xmm1  # B[k][j]
    vmulsd  %xmm0, %xmm1, %xmm1   # *= scale
    vaddsd  (%rdi), %xmm1, %xmm1  # += C[i][j]
    vmovsd  %xmm1, (%rdi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %rdx
    jmp    .Lk_j_scalar_loop

.Lk_next:
    inc    %rbx
    cmp    %r14, %rbx
    jl     .Lk_loop

    # Next row
    inc    %rax
    cmp    %r12, %rax
    jl     .Li_loop

    # Epilogue
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gemm, .-gemm
