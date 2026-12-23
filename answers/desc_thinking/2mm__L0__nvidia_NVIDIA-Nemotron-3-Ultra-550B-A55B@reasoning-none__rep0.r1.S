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

    # Load scalar arguments alpha and beta (passed by reference in R8, R9)
    movsd   (%r8), %xmm0        # xmm0 = alpha
    movsd   (%r9), %xmm1        # xmm1 = beta

    # Broadcast alpha and beta to YMM registers for vector use
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [beta, beta, beta, beta]

    # Load array pointers from stack
    # After 6 pushes (48 bytes), stack args are at RSP+48 + original_offset
    # Original stack layout (after return address):
    # 8(%rsp) = tmp (arg 7)
    # 16(%rsp) = A  (arg 8)
    # 24(%rsp) = B  (arg 9)
    # 32(%rsp) = C  (arg 10)
    # 40(%rsp) = D  (arg 11)
    # Current offsets: 56, 64, 72, 80, 88
    movq    56(%rsp), %r8       # r8  = &tmp
    movq    64(%rsp), %r9       # r9  = &A
    movq    72(%rsp), %r10      # r10 = &B
    movq    80(%rsp), %r11      # r11 = &C
    movq    88(%rsp), %r12      # r12 = &D

    # Save loop bounds to callee-saved registers
    movq    %rdi, %r13          # r13 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r15          # r15 = nk
    movq    %rcx, %rbp          # rbp = nl

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B   (tmp is ni x nj, A is ni x nk, B is nk x nj)
    # Loop i (0..ni-1)
    #   Zero tmp[i, :]
    #   Loop k (0..nk-1)
    #     Load A[i,k], broadcast
    #     Loop j (0..nj-1, step 4)
    #       Load B[k, j:j+3]
    #       tmp += alpha * A_ik * B_kj
    #       Store tmp
    # ---------------------------------------------------------

    xorq    %rdi, %rdi          # i = 0
.loop_i_1:
    cmpq    %r13, %rdi
    jge     .end_loop_i_1

    # Zero tmp[i, 0..nj-1]
    xorq    %rdx, %rdx          # j = 0
.zero_tmp_loop:
    cmpq    %r14, %rdx
    jge     .end_zero_tmp
    leaq    4(%rdx), %rax
    cmpq    %r14, %rax
    jg      .zero_tmp_scalar

    # Vector zero
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    leaq    (%r8,%rax,8), %rax
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $4, %rdx
    jmp     .zero_tmp_loop

.zero_tmp_scalar:
    cmpq    %r14, %rdx
    jge     .end_zero_tmp
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    leaq    (%r8,%rax,8), %rax
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    incq    %rdx
    jmp     .zero_tmp_scalar

.end_zero_tmp:

    xorq    %rsi, %rsi          # k = 0
.loop_k_1:
    cmpq    %r15, %rsi
    jge     .end_loop_k_1

    # Load A[i, k]
    movq    %rdi, %rax
    imulq   %r15, %rax          # rax = i * nk
    addq    %rsi, %rax          # rax = i*nk + k
    leaq    (%r9,%rax,8), %rax  # rax = &A[i,k]
    movsd   (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = [A_ik, A_ik, A_ik, A_ik]

    # Multiply by alpha: ymm2 = alpha * A_ik
    vmulpd  %ymm0, %ymm2, %ymm2 # ymm2 = alpha * A_ik

    xorq    %rdx, %rdx          # j = 0
.loop_j_1:
    cmpq    %r14, %rdx
    jge     .end_loop_j_1

    leaq    4(%rdx), %rax
    cmpq    %r14, %rax
    jg      .scalar_loop_j_1

    # Vector path (j, j+1, j+2, j+3)
    # B[k, j:j+3]
    movq    %rsi, %rax
    imulq   %r14, %rax          # rax = k * nj
    addq    %rdx, %rax          # rax = k*nj + j
    leaq    (%r10,%rax,8), %rax # rax = &B[k, j]
    vmovupd (%rax), %ymm3       # ymm3 = B[k, j:j+3]

    # tmp[i, j:j+3]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    leaq    (%r8,%rax,8), %rax  # rax = &tmp[i, j]
    vmovupd (%rax), %ymm4       # ymm4 = tmp[i, j:j+3]

    # fmadd: tmp = tmp + alpha*A_ik * B_kj
    vfmadd231pd %ymm2, %ymm3, %ymm4  # ymm4 = ymm4 + ymm2 * ymm3

    vmovupd %ymm4, (%rax)       # Store back to tmp

    addq    $4, %rdx
    jmp     .loop_j_1

.scalar_loop_j_1:
    cmpq    %r14, %rdx
    jge     .end_loop_j_1

    # B[k, j]
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    movsd   (%r10,%rax,8), %xmm3

    # tmp[i, j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    leaq    (%r8,%rax,8), %rax
    movsd   (%rax), %xmm4

    # tmp += alpha * A_ik * B_kj
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%rax)

    incq    %rdx
    jmp     .scalar_loop_j_1

.end_loop_j_1:
    incq    %rsi
    jmp     .loop_k_1

.end_loop_k_1:
    incq    %rdi
    jmp     .loop_i_1

.end_loop_i_1:

    # ---------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # Loop i (0..ni-1)
    #   Loop j (0..nl-1)
    #     D[i,j] *= beta
    #   Loop k (0..nj-1)
    #     Load tmp[i,k], broadcast
    #     Loop j (0..nl-1, step 4)
    #       Load C[k, j:j+3]
    #       Load D[i, j:j+3]
    #       D = D + tmp_ik * C_kj
    #       Store D
    # ---------------------------------------------------------

    xorq    %rdi, %rdi          # i = 0
.loop_i_2:
    cmpq    %r13, %rdi
    jge     .end_loop_i_2

    # Scale D[i, :] by beta
    xorq    %rdx, %rdx          # j = 0
.scale_d_loop:
    cmpq    %rbp, %rdx
    jge     .end_scale_d
    leaq    4(%rdx), %rax
    cmpq    %rbp, %rax
    jg      .scale_d_scalar

    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    vmovupd (%rax), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $4, %rdx
    jmp     .scale_d_loop

.scale_d_scalar:
    cmpq    %rbp, %rdx
    jge     .end_scale_d
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    movsd   (%rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    movsd   %xmm4, (%rax)
    incq    %rdx
    jmp     .scale_d_scalar

.end_scale_d:

    xorq    %rsi, %rsi          # k = 0
.loop_k_2:
    cmpq    %r14, %rsi
    jge     .end_loop_k_2

    # Load tmp[i, k]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    leaq    (%r8,%rax,8), %rax
    movsd   (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = [tmp_ik, tmp_ik, tmp_ik, tmp_ik]

    xorq    %rdx, %rdx          # j = 0
.loop_j_2:
    cmpq    %rbp, %rdx
    jge     .end_loop_j_2

    leaq    4(%rdx), %rax
    cmpq    %rbp, %rax
    jg      .scalar_loop_j_2

    # Vector path
    # C[k, j:j+3]
    movq    %rsi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm3       # ymm3 = C[k, j:j+3]

    # D[i, j:j+3]
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    vmovupd (%rax), %ymm4       # ymm4 = D[i, j:j+3]

    # D = D + tmp_ik * C_kj  (D already scaled by beta)
    vfmadd231pd %ymm2, %ymm3, %ymm4 # ymm4 = ymm4 + ymm2 * ymm3

    vmovupd %ymm4, (%rax)       # Store D

    addq    $4, %rdx
    jmp     .loop_j_2

.scalar_loop_j_2:
    cmpq    %rbp, %rdx
    jge     .end_loop_j_2

    # C[k, j]
    movq    %rsi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    movsd   (%r11,%rax,8), %xmm3

    # D[i, j]
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    movsd   (%rax), %xmm4

    # D = D + tmp_ik * C_kj
    vfmadd231sd %xmm2, %xmm3, %xmm4

    movsd   %xmm4, (%rax)

    incq    %rdx
    jmp     .scalar_loop_j_2

.end_loop_j_2:
    incq    %rsi
    jmp     .loop_k_2

.end_loop_k_2:
    incq    %rdi
    jmp     .loop_i_2

.end_loop_i_2:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
