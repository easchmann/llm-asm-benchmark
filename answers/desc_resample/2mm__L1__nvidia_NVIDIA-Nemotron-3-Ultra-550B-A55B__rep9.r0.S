.section .text
.global mm2
.type mm2, @function
mm2:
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
    # Argument layout (System V AMD64):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    #   xmm0 = alpha, xmm1 = beta
    #   r8 = tmp, r9 = A
    #   Stack: [rsp+8] = B, [rsp+16] = C, [rsp+24] = D (relative to original rsp)
    # After 6 pushes, original rsp = current rsp + 48.
    # So B at 56(%rsp), C at 64(%rsp), D at 72(%rsp).
    # ============================================================
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %rbx      # D (use rbx for D pointer)

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd  %xmm0, %ymm2  # ymm2 = alpha
    vbroadcastsd  %xmm1, %ymm3  # ymm3 = beta

    # ============================================================
    # First multiplication: tmp = alpha * A * B
    #   tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # Loop order: i -> j_chunk(4) -> k
    # ============================================================
    xorq    %rsi, %rsi          # i = 0
.L_i_loop_1:
    cmpq    %rsi, %r12
    jge     .L_i_loop_1_end

    # A_row = A + i * nk
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %r9, %rax           # %rax = A_row

    # tmp_row = tmp + i * nj
    movq    %rsi, %rcx
    imulq   %r13, %rcx
    addq    %r8, %rcx           # %rcx = tmp_row

    # Vectorized j_chunk loop (step 4)
    xorq    %rdi, %rdi          # j_chunk = 0
    jmp     .L_vec_check_1
.L_vec_loop_1:
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    # k loop
    xorq    %rdx, %rdx          # k = 0
.L_k_loop_1:
    cmpq    %rdx, %r14
    jge     .L_k_loop_1_end

    # Load A[i][k] and broadcast
    vmovsd  (%rax, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_row = B + k * nj
    movq    %rdx, %rbp
    imulq   %r13, %rbp
    addq    %r10, %rbp          # %rbp = B_row

    # Load 4 elements of B[k][j_chunk..j_chunk+3]
    vmovupd (%rbp, %rdi, 8), %ymm4

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_k_loop_1
.L_k_loop_1_end:

    # Multiply by alpha
    vmulpd  %ymm2, %ymm0, %ymm0

    # Store to tmp_row
    vmovupd %ymm0, (%rcx, %rdi, 8)

    addq    $4, %rdi            # next j_chunk
.L_vec_check_1:
    leaq    4(%rdi), %rax
    cmpq    %rax, %r13
    jbe     .L_vec_loop_1

    # Scalar remainder loop for j (nj % 4 != 0)
    # %rdi holds first remainder index, %rcx = tmp_row, %rax = A_row
.L_scalar_j_loop_1:
    cmpq    %rdi, %r13
    jbe     .L_scalar_j_done_1

    vxorpd  %xmm0, %xmm0, %xmm0 # scalar sum = 0
    xorq    %rdx, %rdx          # k = 0
.L_scalar_k_loop_1:
    cmpq    %rdx, %r14
    jge     .L_scalar_k_done_1

    vmovsd  (%rax, %rdx, 8), %xmm1   # A[i][k]

    # B_row = B + k * nj
    movq    %rdx, %rbp
    imulq   %r13, %rbp
    addq    %r10, %rbp
    vmovsd  (%rbp, %rdi, 8), %xmm4   # B[k][j]

    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_scalar_k_loop_1
.L_scalar_k_done_1:

    # Multiply by alpha (xmm2 holds alpha in low lane)
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %rdi, 8)   # store to tmp

    incq    %rdi
    jmp     .L_scalar_j_loop_1
.L_scalar_j_done_1:

    incq    %rsi                # next i
    jmp     .L_i_loop_1
.L_i_loop_1_end:

    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    #   D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # Loop order: i -> j_chunk(4) -> k
    # ============================================================
    xorq    %rsi, %rsi          # i = 0
.L_i_loop_2:
    cmpq    %rsi, %r12
    jge     .L_i_loop_2_end

    # tmp_row = tmp + i * nj
    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r8, %rax           # %rax = tmp_row

    # D_row = D + i * nl
    movq    %rsi, %rcx
    imulq   %r15, %rcx
    addq    %rbx, %rcx          # %rcx = D_row

    # Vectorized j_chunk loop (step 4)
    xorq    %rdi, %rdi          # j_chunk = 0
    jmp     .L_vec_check_2
.L_vec_loop_2:
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    # k loop (0 .. nj-1)
    xorq    %rdx, %rdx          # k = 0
.L_k_loop_2:
    cmpq    %rdx, %r13
    jge     .L_k_loop_2_end

    # Load tmp[i][k] and broadcast
    vmovsd  (%rax, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C_row = C + k * nl
    movq    %rdx, %rbp
    imulq   %r15, %rbp
    addq    %r11, %rbp          # %rbp = C_row

    # Load 4 elements of C[k][j_chunk..j_chunk+3]
    vmovupd (%rbp, %rdi, 8), %ymm4

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_k_loop_2
.L_k_loop_2_end:

    # Load D chunk, compute beta*D + accumulator, store
    vmovupd (%rcx, %rdi, 8), %ymm4   # D_chunk
    vmulpd  %ymm3, %ymm4, %ymm4      # beta * D_chunk
    vaddpd  %ymm0, %ymm4, %ymm4      # + accumulator
    vmovupd %ymm4, (%rcx, %rdi, 8)   # store back to D

    addq    $4, %rdi            # next j_chunk
.L_vec_check_2:
    leaq    4(%rdi), %rdx
    cmpq    %rdx, %r15
    jbe     .L_vec_loop_2

    # Scalar remainder loop for j (nl % 4 != 0)
    # %rdi holds first remainder index, %rcx = D_row, %rax = tmp_row
.L_scalar_j_loop_2:
    cmpq    %rdi, %r15
    jbe     .L_scalar_j_done_2

    vxorpd  %xmm0, %xmm0, %xmm0 # scalar sum = 0
    xorq    %rdx, %rdx          # k = 0
.L_scalar_k_loop_2:
    cmpq    %rdx, %r13
    jge     .L_scalar_k_done_2

    vmovsd  (%rax, %rdx, 8), %xmm1   # tmp[i][k]

    # C_row = C + k * nl
    movq    %rdx, %rbp
    imulq   %r15, %rbp
    addq    %r11, %rbp
    vmovsd  (%rbp, %rdi, 8), %xmm4   # C[k][j]

    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_scalar_k_loop_2
.L_scalar_k_done_2:

    # Load D[j], compute beta*D + sum, store
    vmovsd  (%rcx, %rdi, 8), %xmm4   # D[j]
    vmulsd  %xmm3, %xmm4, %xmm4      # beta * D[j] (xmm3 = beta low lane)
    vaddsd  %xmm0, %xmm4, %xmm4      # + sum
    vmovsd  %xmm4, (%rcx, %rdi, 8)   # store back

    incq    %rdi
    jmp     .L_scalar_j_loop_2
.L_scalar_j_done_2:

    incq    %rsi                # next i
    jmp     .L_i_loop_2
.L_i_loop_2_end:

    # ============================================================
    # Epilogue
    # ============================================================
    vzeroupper                  # avoid AVX-SSE transition penalty
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
