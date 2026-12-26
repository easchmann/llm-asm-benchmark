.globl mm2
.text
mm2:
    # Arguments (System V AMD64):
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   rcx = nl
    #   xmm0 = alpha
    #   xmm1 = beta
    #   r8  = tmp
    #   r9  = A
    #   8(%rsp)  = B
    #   16(%rsp) = C
    #   24(%rsp) = D

    pushq   %rbx        # %rbx = B
    pushq   %rbp        # %rbp = C
    pushq   %r12        # %r12 = D
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rbx, %rax
    movq    56(%rsp), %rbx      # B
    movq    64(%rsp), %rbp      # C
    movq    72(%rsp), %r12      # D

    # Move scalar sizes to callee-saved registers
    movq    %rdi, %r13          # r13 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r15          # r15 = nk

    # Broadcast alpha and beta into ymm registers
    vbroadcastsd %xmm0, %ymm15  # ymm15 = [alpha x4]
    vbroadcastsd %xmm1, %ymm14  # ymm14 = [beta x4]

    # =====================================================================
    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =====================================================================

    xorl    %eax, %eax          # i = 0

.L1_i:
    cmpq    %r13, %rax
    jge     .L1_done

    pushq   %rax
    pushq   %rcx

    # rsi = &A[i][0]
    movq    %rax, %rsi
    imulq   %r15, %rsi
    leaq    (%r9, %rsi, 8), %rsi

    # rdi = &tmp[i][0]
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    (%r8, %rdi, 8), %rdi

    xorq    %rdx, %rdx          # j = 0

.L1_j:
    cmpq    %r14, %rdx
    jge     .L1_j_done

    # Try to process 4 columns at once
    movq    %rdx, %rcx
    addq    $4, %rcx
    cmpq    %r14, %rcx
    jg      .L1_j_scalar

    # ---- AVX path: process j..j+3 ----
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %ecx, %ecx          # k = 0
.L1_k_avx:
    cmpq    %r15, %rcx
    jge     .L1_k_avx_done

    vbroadcastsd (%rsi, %rcx, 8), %ymm2

    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%rbx, %rax, 8), %rax
    vmovupd (%rax, %rdx, 8), %ymm3

    vfmadd231pd %ymm3, %ymm2, %ymm0

    incq    %rcx
    jmp     .L1_k_avx

.L1_k_avx_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rdx, 8)

    addq    $4, %rdx
    jmp     .L1_j

.L1_j_scalar:
    cmpq    %r14, %rdx
    jge     .L1_j_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %ecx, %ecx
.L1_k_scalar:
    cmpq    %r15, %rcx
    jge     .L1_k_scalar_done

    vmovsd  (%rsi, %rcx, 8), %xmm2

    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%rbx, %rax, 8), %rax
    vmovsd  (%rax, %rdx, 8), %xmm3

    vfmadd231sd %xmm3, %xmm2, %xmm0

    incq    %rcx
    jmp     .L1_k_scalar

.L1_k_scalar_done:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi, %rdx, 8)

    incq    %rdx
    jmp     .L1_j_scalar

.L1_j_done:
    popq    %rcx
    popq    %rax

    incq    %rax
    jmp     .L1_i

.L1_done:

    # =====================================================================
    # Part 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =====================================================================

    xorl    %eax, %eax          # i = 0

.L2_i:
    cmpq    %r13, %rax
    jge     .L2_done

    pushq   %rax
    pushq   %rcx

    # rsi = &tmp[i][0]
    movq    %rax, %rsi
    imulq   %r14, %rsi
    leaq    (%r8, %rsi, 8), %rsi

    # rdi = &D[i][0]
    movq    %rax, %rdi
    movq    %rcx, %r9
    imulq   %r9, %rdi
    leaq    (%r12, %rdi, 8), %rdi

    xorq    %rdx, %rdx          # j = 0

.L2_j:
    cmpq    %rcx, %rdx
    jge     .L2_j_done

    # Try to process 4 columns at once
    movq    %rdx, %r9
    addq    $4, %r9
    cmpq    %rcx, %r9
    jg      .L2_j_scalar

    # ---- AVX path ----
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %r9d, %r9d          # k = 0
.L2_k_avx:
    cmpq    %r14, %r9
    jge     .L2_k_avx_done

    vbroadcastsd (%rsi, %r9, 8), %ymm2

    movq    %r9, %r10
    imulq   %rcx, %r10
    leaq    (%rbp, %r10, 8), %r10
    vmovupd (%r10, %rdx, 8), %ymm3

    vfmadd231pd %ymm3, %ymm2, %ymm0

    incq    %r9
    jmp     .L2_k_avx

.L2_k_avx_done:
    vmovupd (%rdi, %rdx, 8), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm4

    vmovupd %ymm4, (%rdi, %rdx, 8)

    addq    $4, %rdx
    jmp     .L2_j

.L2_j_scalar:
    cmpq    %rcx, %rdx
    jge     .L2_j_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %r9d, %r9d
.L2_k_scalar:
    cmpq    %r14, %r9
    jge     .L2_k_scalar_done

    vmovsd  (%rsi, %r9, 8), %xmm2

    movq    %r9, %r10
    imulq   %rcx, %r10
    leaq    (%rbp, %r10, 8), %r10
    vmovsd  (%r10, %rdx, 8), %xmm3

    vfmadd231sd %xmm3, %xmm2, %xmm0

    incq    %r9
    jmp     .L2_k_scalar

.L2_k_scalar_done:
    vmovsd  (%rdi, %rdx, 8), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm4
    vmovsd  %xmm4, (%rdi, %rdx, 8)

    incq    %rdx
    jmp     .L2_j_scalar

.L2_j_done:
    popq    %rcx
    popq    %rax

    incq    %rax
    jmp     .L2_i

.L2_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
