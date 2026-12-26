.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (B, C, D)
    # After 6 pushes, rsp offset = 48. Original stack args: B at 8(%rsp_old), C at 16, D at 24.
    movq    56(%rsp), %r10    # B
    movq    64(%rsp), %r11    # C
    movq    72(%rsp), %r12    # D

    # Register assignment:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %xmm0 = alpha, %xmm1 = beta
    # %r8 = tmp, %r9 = A, %r10 = B, %r11 = C, %r12 = D
    # Save nl in %rbp (callee-saved)
    movq    %rcx, %rbp

    # Save beta immediately (xmm1 is volatile and will be clobbered)
    vmovapd %xmm1, %xmm5           # xmm5 = beta
    # Broadcast alpha to YMM0 (4 doubles) for vector use
    vbroadcastsd %xmm0, %ymm0      # ymm0 = alpha

    xorq    %rax, %rax             # i = 0
.loop_i_tmp:
    cmpq    %rdi, %rax
    jge     .done_tmp

    xorq    %rbx, %rbx             # j = 0
.loop_j_tmp_vec:
    # Vector loop: process 4 columns at a time
    leaq    4(%rbx), %rcx
    cmpq    %rsi, %rcx
    jg      .loop_j_tmp_scalar     # not enough for a full vector

    vxorpd  %ymm1, %ymm1, %ymm1    # sum = 0

    xorq    %rcx, %rcx             # k = 0
.loop_k_tmp_vec:
    cmpq    %rdx, %rcx
    jge     .end_k_tmp_vec

    # Load A[i, k] and broadcast
    movq    %rax, %r13
    imulq   %rdx, %r13             # i * nk
    addq    %rcx, %r13             # + k
    leaq    (%r9, %r13, 8), %r13   # address of A[i,k]
    vbroadcastsd (%r13), %ymm2

    # Load B[k, j:j+3] (4 doubles)
    movq    %rcx, %r14
    imulq   %rsi, %r14             # k * nj
    addq    %rbx, %r14             # + j
    leaq    (%r10, %r14, 8), %r14  # address of B[k,j]
    vmovupd (%r14), %ymm3

    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    incq    %rcx
    jmp     .loop_k_tmp_vec

.end_k_tmp_vec:
    # Scale by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to tmp[i, j:j+3]
    movq    %rax, %r13
    imulq   %rsi, %r13             # i * nj
    addq    %rbx, %r13             # + j
    leaq    (%r8, %r13, 8), %r13
    vmovupd %ymm1, (%r13)

    addq    $4, %rbx
    jmp     .loop_j_tmp_vec

.loop_j_tmp_scalar:
    cmpq    %rsi, %rbx
    jge     .next_i_tmp

    # Scalar loop for remaining columns (1-3)
    vxorpd  %xmm1, %xmm1, %xmm1    # sum = 0
    xorq    %rcx, %rcx             # k = 0
.loop_k_tmp_scalar:
    cmpq    %rdx, %rcx
    jge     .end_k_tmp_scalar

    # Load A[i,k]
    movq    %rax, %r13
    imulq   %rdx, %r13
    addq    %rcx, %r13
    leaq    (%r9, %r13, 8), %r13
    vmovsd  (%r13), %xmm2

    # Load B[k,j]
    movq    %rcx, %r14
    imulq   %rsi, %r14
    addq    %rbx, %r14
    leaq    (%r10, %r14, 8), %r14
    vmovsd  (%r14), %xmm3

    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    incq    %rcx
    jmp     .loop_k_tmp_scalar

.end_k_tmp_scalar:
    # Scale by alpha (xmm0 holds alpha)
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store to tmp[i,j]
    movq    %rax, %r13
    imulq   %rsi, %r13
    addq    %rbx, %r13
    leaq    (%r8, %r13, 8), %r13
    vmovsd  %xmm1, (%r13)

    incq    %rbx
    jmp     .loop_j_tmp_scalar

.next_i_tmp:
    incq    %rax
    jmp     .loop_i_tmp

.done_tmp:
    # ---------- Compute D = tmp * C + beta * D ----------
    # Broadcast beta to YMM0 for vector use (beta saved in xmm5)
    vbroadcastsd %xmm5, %ymm0      # ymm0 = beta

    xorq    %rax, %rax             # i = 0
.loop_i_D:
    cmpq    %rdi, %rax
    jge     .done_D

    xorq    %rbx, %rbx             # l = 0
.loop_l_D_vec:
    # Vector loop: process 4 columns of D at a time
    leaq    4(%rbx), %rcx
    cmpq    %rbp, %rcx             # nl in rbp
    jg      .loop_l_D_scalar

    # Load D[i, l:l+3]
    movq    %rax, %r13
    imulq   %rbp, %r13             # i * nl
    addq    %rbx, %r13             # + l
    leaq    (%r12, %r13, 8), %r13  # address of D[i,l]
    vmovupd (%r13), %ymm1

    # beta * D
    vmulpd  %ymm0, %ymm1, %ymm1

    vxorpd  %ymm2, %ymm2, %ymm2    # sum = 0

    xorq    %rdx, %rdx             # j = 0
.loop_j_D_vec:
    cmpq    %rsi, %rdx
    jge     .end_j_D_vec

    # Load tmp[i, j] and broadcast
    movq    %rax, %r14
    imulq   %rsi, %r14             # i * nj
    addq    %rdx, %r14             # + j
    leaq    (%r8, %r14, 8), %r14
    vbroadcastsd (%r14), %ymm3

    # Load C[j, l:l+3]
    movq    %rdx, %r15
    imulq   %rbp, %r15             # j * nl
    addq    %rbx, %r15             # + l
    leaq    (%r11, %r15, 8), %r15
    vmovupd (%r15), %ymm4

    # Multiply and accumulate
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq    %rdx
    jmp     .loop_j_D_vec

.end_j_D_vec:
    # Add sum to beta*D
    vaddpd  %ymm2, %ymm1, %ymm1

    # Store D[i, l:l+3]
    vmovupd %ymm1, (%r13)

    addq    $4, %rbx
    jmp     .loop_l_D_vec

.loop_l_D_scalar:
    cmpq    %rbp, %rbx
    jge     .next_i_D

    # Scalar loop for remaining columns (1-3)
    # Load D[i, l]
    movq    %rax, %r13
    imulq   %rbp, %r13
    addq    %rbx, %r13
    leaq    (%r12, %r13, 8), %r13
    vmovsd  (%r13), %xmm1

    # beta * D (beta in xmm5)
    vmulsd  %xmm5, %xmm1, %xmm1

    vxorpd  %xmm2, %xmm2, %xmm2    # sum = 0
    xorq    %rdx, %rdx             # j = 0
.loop_j_D_scalar:
    cmpq    %rsi, %rdx
    jge     .end_j_D_scalar

    # Load tmp[i, j]
    movq    %rax, %r14
    imulq   %rsi, %r14
    addq    %rdx, %r14
    leaq    (%r8, %r14, 8), %r14
    vmovsd  (%r14), %xmm3

    # Load C[j, l]
    movq    %rdx, %r15
    imulq   %rbp, %r15
    addq    %rbx, %r15
    leaq    (%r11, %r15, 8), %r15
    vmovsd  (%r15), %xmm4

    vmulsd  %xmm4, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rdx
    jmp     .loop_j_D_scalar

.end_j_D_scalar:
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13)

    incq    %rbx
    jmp     .loop_l_D_scalar

.next_i_D:
    incq    %rax
    jmp     .loop_i_D

.done_D:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
