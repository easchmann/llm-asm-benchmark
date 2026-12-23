.globl mm2
.text
mm2:
    # Arguments (System V AMD64):
    #   rdi: ni
    #   rsi: nj
    #   rdx: nk
    #   rcx: nl
    #   xmm0: alpha (double)
    #   xmm1: beta (double)
    #   r8: tmp (double*)
    #   r9: A (const double*)
    #   8(%rsp) at entry: B
    #   16(%rsp) at entry: C
    #   24(%rsp) at entry: D

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Align stack to 16 bytes (6 pushes = 48 bytes; entry rsp was 8 mod 16)
    subq    $8, %rsp

    load_stack arg_B, 64
    load_stack arg_C, 72
    load_stack arg_D, 80

    # Move scalar sizes to callee-saved registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = nl

    # Broadcast alpha and beta into ymm registers
    vbroadcastsd %xmm0, %ymm15  # ymm15 = [alpha x4]
    vbroadcastsd %xmm1, %ymm14  # ymm14 = [beta x4]

    # =====================================================================
    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =====================================================================

    xorq    %rcx, %rcx          # rcx = i
.L1_i:
    cmpq    %r12, %rcx
    jge     .L1_done

    # A_row = A + i * nk * 8
    movq    %rcx, %rax
    imulq   %r14, %rax
    load_stack arg_A, 8
    leaq    (%rsi, %rax, 8), %rsi   # rsi = &A[i][0]

    # tmp_row = tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    load_stack arg_tmp, 0
    leaq    (%r8, %rax, 8), %r8     # r8 = &tmp[i][0]

    xorq    %rdi, %rdi          # rdi = j
.L1_j:
    cmpq    %r13, %rdi
    jge     .L1_i_next

    # Check if we can process 4 columns at once
    movq    %rdi, %rax
    addq    $4, %rax
    cmpq    %r13, %rax
    jg      .L1_j_scalar

    # ---- AVX path: process j, j+1, j+2, j+3 ----
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdx, %rdx          # rdx = k
.L1_k_avx:
    cmpq    %r14, %rdx
    jge     .L1_k_avx_done

    vbroadcastsd (%rsi, %rdx, 8), %ymm2

    # Load B[k][j..j+3]
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    vmovupd (%rbx, %rax, 8), %ymm3

    vfmadd231pd %ymm2, %ymm3, %ymm0

    incq    %rdx
    jmp     .L1_k_avx
.L1_k_avx_done:

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rdi, 8)

    addq    $4, %rdi
    jmp     .L1_j

.L1_j_scalar:
    cmpq    %r13, %rdi
    jge     .L1_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L1_k_scalar:
    cmpq    %r14, %rdx
    jge     .L1_k_scalar_done

    vmovsd  (%rsi, %rdx, 8), %xmm2

    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    vmovsd  (%rbx, %rax, 8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0

    incq    %rdx
    jmp     .L1_k_scalar
.L1_k_scalar_done:

    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8, %rdi, 8)

    incq    %rdi
    jmp     .L1_j_scalar

.L1_i_next:
    incq    %rcx
    jmp     .L1_i

.L1_done:

    # =====================================================================
    # Part 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =====================================================================

    xorq    %rcx, %rcx          # rcx = i
.L2_i:
    cmpq    %r12, %rcx
    jge     .L2_done

    # tmp_row = tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    load_stack arg_tmp, 0
    leaq    (%rsi, %rax, 8), %rsi   # rsi = &tmp[i][0]

    # D_row = D + i * nl * 8
    movq    %rcx, %rax
    imulq   %r15, %rax
    load_stack arg_D, 24
    leaq    (%r11, %rax, 8), %r8    # r8 = &D[i][0]

    xorq    %rdi, %rdi          # rdi = j
.L2_j:
    cmpq    %r15, %rdi
    jge     .L2_i_next

    # Check if we can process 4 columns at once
    movq    %rdi, %rax
    addq    $4, %rax
    cmpq    %r15, %rax
    jg      .L2_j_scalar

    # ---- AVX path ----
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdx, %rdx          # rdx = k
.L2_k_avx:
    cmpq    %r13, %rdx
    jge     .L2_k_avx_done

    vbroadcastsd (%rsi, %rdx, 8), %ymm2

    # Load C[k][j..j+3]
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    vmovupd (%r10, %rax, 8), %ymm3

    vfmadd231pd %ymm2, %ymm3, %ymm0

    incq    %rdx
    jmp     .L2_k_avx
.L2_k_avx_done:

    vmovupd (%r8, %rdi, 8), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm4, (%r8, %rdi, 8)

    addq    $4, %rdi
    jmp     .L2_j

.L2_j_scalar:
    cmpq    %r15, %rdi
    jge     .L2_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L2_k_scalar:
    cmpq    %r13, %rdx
    jge     .L2_k_scalar_done

    vmovsd  (%rsi, %rdx, 8), %xmm2

    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    vmovsd  (%r10, %rax, 8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0

    incq    %rdx
    jmp     .L2_k_scalar
.L2_k_scalar_done:

    vmovsd  (%r8, %rdi, 8), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8, %rdi, 8)

    incq    %rdi
    jmp     .L2_j_scalar

.L2_i_next:
    incq    %rcx
    jmp     .L2_i

.L2_done:

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
