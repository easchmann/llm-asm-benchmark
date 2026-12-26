    .text
    .globl gemm
    .p2align 4
gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta,
    #           double *C, const double *A, const double *B)
    # %rdi = ni, %rsi = nj, %rdx = nk, %xmm0 = alpha, %xmm1 = beta
    # %rcx = C, %r8 = A, %r9 = B
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $24, %rsp

    movq   %rdi, %r12                # r12 = ni
    movq   %rsi, %r13                # r13 = nj
    movq   %rdx, %r14                # r14 = nk
    movq   %rcx, %r15                # r15 = C (row pointer)
    movq   %r8, %rbx                 # rbx = A (row pointer)

    salq   $3, %rsi                  # nj * 8
    movq   %rsi, (%rsp)              # [rsp]     = C/B row stride
    salq   $3, %rdx                  # nk * 8
    movq   %rdx, 8(%rsp)             # [rsp + 8] = A row stride

    movq   %r9, %rbp                 # rbp = B base

    # keep scalars in registers:
    # %xmm8 = alpha, %xmm9 = beta, %ymm10 = beta broadcast to 4 lanes
    vmovapd     %xmm0, %xmm8
    vmovapd     %xmm1, %xmm9
    vbroadcastsd %xmm9, %ymm10

.row_loop:
    # ---------------------------------------------------------------
    # Step 1: C[i][j] = beta * C[i][j] for all j
    # ---------------------------------------------------------------
    movq   %r15, %rax                # rax = &C[i][0]
    movq   %r13, %rdi                # j count
.scale_vec:
    cmpq   $4, %rdi
    jl     .scale_tail
    vmovupd     (%rax), %ymm0
    vmulpd %ymm10, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq   $32, %rax
    subq   $4, %rdi
    jmp    .scale_vec
.scale_tail:
    testq  %rdi, %rdi
    jz     .scale_done
    vmulsd (%rax), %xmm9, %xmm0
    vmovsd %xmm0, (%rax)
    addq   $8, %rax
    decq   %rdi
    jmp    .scale_tail
.scale_done:

    # ---------------------------------------------------------------
    # Step 2: for k = 0..nk-1:
    #           C[i][j] += (alpha * A[i][k]) * B[k][j]   for all j
    # ---------------------------------------------------------------
    movq   %r14, %rcx                # k count
    movq   %rbx, %rax                # rax = &A[i][0]
    movq   %rbp, %rdx                # rdx = B base (will walk rows)
.k_loop:
    vmulsd (%rax), %xmm8, %xmm0      # s = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm1        # ymm1 = s in all lanes
    movq   %rdx, %rsi                # rsi = &B[k][0]
    movq   %r15, %r11                # r11 = &C[i][0]
    movq   %r13, %rdi                # j count
.j_vec:
    cmpq   $4, %rdi
    jl     .j_tail
    vmovupd (%rsi), %ymm2            # B[k][j..j+3]
    vmovupd (%r11), %ymm3            # C[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm3  # C += s * B
    vmovupd %ymm3, (%r11)
    addq   $32, %rsi
    addq   $32, %r11
    subq   $4, %rdi
    jmp    .j_vec
.j_tail:
    testq  %rdi, %rdi
    jz     .j_next
    vmulsd (%rsi), %xmm1, %xmm2      # s * B[k][j]
    vmovsd (%r11), %xmm3             # C[i][j]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r11)
    addq   $8, %rsi
    addq   $8, %r11
    decq   %rdi
    jmp    .j_tail
.j_next:
    addq   $8, %rax                  # next A[i][k]
    addq   (%rsp), %rdx              # next B row (stride nj*8)
    decq   %rcx
    jnz    .k_loop

    # advance to next row of A and C
    addq   8(%rsp), %rbx             # A row stride = nk*8
    addq   (%rsp), %r15              # C row stride = nj*8
    decq   %r12
    jnz    .row_loop

    addq   $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size gemm, . - gemm
