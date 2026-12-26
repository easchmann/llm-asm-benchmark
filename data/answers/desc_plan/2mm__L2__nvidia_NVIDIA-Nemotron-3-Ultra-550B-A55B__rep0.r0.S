.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, then load arguments
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes), stack arguments are at:
    #   B : 56(%rsp)   (original 8(%rsp) + 48)
    #   C : 64(%rsp)   (original 16(%rsp) + 48)
    #   D : 72(%rsp)   (original 24(%rsp) + 48)
    movq    56(%rsp), %r10        # B  (nk × nj)
    movq    64(%rsp), %r11        # C  (nj × nl)
    movq    72(%rsp), %rbx        # D  (ni × nl)  – we keep D in callee-saved RBX

    # Register arguments (first six integer/pointer args)
    movq    %rdi, %r12            # ni
    movq    %rsi, %r13            # nj
    movq    %rdx, %r14            # nk
    movq    %rcx, %r15            # nl
    # tmp in %r8, A in %r9, alpha in %xmm0, beta in %xmm1

    # Broadcast scalars to full YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta  (4 copies)

    # ------------------------------------------------------------
    # 1. Zero tmp (ni × nj)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi                    # i = 0
.L_zero_i:
    cmpq    %r12, %rdi
    jge     .L_zero_i_end

    # tmp_row = tmp + i * nj * 8
    movq    %rdi, %rax
    imulq   %r13, %rax                    # rax = i * nj
    leaq    (%r8, %rax, 8), %rcx          # rcx = tmp_row pointer

    # Vector part (4 doubles per iteration)
    movq    %r13, %rdx
    shrq    $2, %rdx                      # rdx = nj / 4
    vxorpd  %ymm4, %ymm4, %ymm4           # zero vector
.L_zero_vec:
    testq   %rdx, %rdx
    jz      .L_zero_scalar
    vmovupd %ymm4, (%rcx)
    addq    $32, %rcx
    decq    %rdx
    jmp     .L_zero_vec

    # Scalar remainder (nj % 4 elements)
.L_zero_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx                      # rdx = nj % 4
    testq   %rdx, %rdx
    jz      .L_zero_i_next
.L_zero_scalar_loop:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .L_zero_scalar_loop

.L_zero_i_next:
    incq    %rdi
    jmp     .L_zero_i
.L_zero_i_end:

    # ------------------------------------------------------------
    # 2. First matmul: tmp = alpha * A * B
    #    tmp (ni×nj) = alpha * A (ni×nk) * B (nk×nj)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi                    # i = 0
.L_matmul1_i:
    cmpq    %r12, %rdi
    jge     .L_matmul1_i_end

    # tmp_row_base = tmp + i * nj * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r8, %rax, 8), %rcx
    movq    %rcx, -8(%rsp)                # spill tmp_row_base to red zone

    # A_row_base = A + i * nk * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r9, %rax, 8), %rbp          # rbp = A_row_base

    xorq    %rsi, %rsi                    # k = 0
.L_matmul1_k:
    cmpq    %r14, %rsi
    jge     .L_matmul1_k_end

    # Load A_ik, broadcast, multiply by alpha
    vmovsd  (%rbp, %rsi, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2           # ymm2 = alpha * A_ik

    # B_row_base = B + k * nj * 8
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r10, %rax, 8), %rax         # rax = B_row_base (will become current B pointer)

    # Reload tmp_row_base for this k
    movq    -8(%rsp), %rcx                # rcx = current tmp pointer

    # Vector loop over j (step 4)
    movq    %r13, %rdx
    shrq    $2, %rdx                      # rdx = nj / 4
.L_matmul1_j_vec:
    testq   %rdx, %rdx
    jz      .L_matmul1_j_scalar
    vmovupd (%rax), %ymm3                 # load 4 B elements
    vmovupd (%rcx), %ymm4                 # load 4 tmp elements
    vfmadd231pd %ymm2, %ymm3, %ymm4       # tmp += (alpha*A_ik) * B
    vmovupd %ymm4, (%rcx)                 # store
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jmp     .L_matmul1_j_vec

    # Scalar remainder over j
.L_matmul1_j_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx                      # rdx = nj % 4
    testq   %rdx, %rdx
    jz      .L_matmul1_k_next
.L_matmul1_j_scalar_loop:
    vmovsd  (%rax), %xmm3                 # load B
    vmulsd  %xmm2, %xmm3, %xmm3           # multiply by alpha*A_ik (xmm2 holds low 64 bits)
    vaddsd  (%rcx), %xmm3, %xmm3          # add tmp
    vmovsd  %xmm3, (%rcx)                 # store
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .L_matmul1_j_scalar_loop

.L_matmul1_k_next:
    incq    %rsi
    jmp     .L_matmul1_k
.L_matmul1_k_end:
    incq    %rdi
    jmp     .L_matmul1_i
.L_matmul1_i_end:

    # ------------------------------------------------------------
    # 3. Scale D by beta: D = beta * D   (D is ni × nl)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi                    # i = 0
.L_scale_i:
    cmpq    %r12, %rdi
    jge     .L_scale_i_end

    # D_row = D + i * nl * 8
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %rcx         # rcx = D_row pointer

    movq    %r15, %rdx
    shrq    $2, %rdx                      # rdx = nl / 4
.L_scale_vec:
    testq   %rdx, %rdx
    jz      .L_scale_scalar
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4           # multiply by beta
    vmovupd %ymm4, (%rcx)
    addq    $32, %rcx
    decq    %rdx
    jmp     .L_scale_vec

.L_scale_scalar:
    movq    %r15, %rdx
    andq    $3, %rdx                      # rdx = nl % 4
    testq   %rdx, %rdx
    jz      .L_scale_i_next
.L_scale_scalar_loop:
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4           # multiply by beta (xmm1 holds beta)
    vmovsd  %xmm4, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .L_scale_scalar_loop

.L_scale_i_next:
    incq    %rdi
    jmp     .L_scale_i
.L_scale_i_end:

    # ------------------------------------------------------------
    # 4. Second matmul: D += tmp * C
    #    D (ni×nl) += tmp (ni×nj) * C (nj×nl)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi                    # i = 0
.L_matmul2_i:
    cmpq    %r12, %rdi
    jge     .L_matmul2_i_end

    # tmp_row_base = tmp + i * nj * 8  (keep in rcx for the whole j loop)
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r8, %rax, 8), %rcx          # rcx = tmp_row_base

    # D_row_base = D + i * nl * 8  (spill to red zone, reload per j)
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %rax
    movq    %rax, -8(%rsp)                # spill D_row_base

    xorq    %rsi, %rsi                    # j = 0
.L_matmul2_j:
    cmpq    %r13, %rsi
    jge     .L_matmul2_j_end

    # Load tmp_ij = tmp_row_base[j*8], broadcast
    vmovsd  (%rcx, %rsi, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row_base = C + j * nl * 8  (will become current C pointer)
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r11, %rax, 8), %rax         # rax = current C pointer

    # Load D_row_base into rbp for current D pointer
    movq    -8(%rsp), %rbp                # rbp = current D pointer

    # Vector loop over l (step 4)
    movq    %r15, %rdx
    shrq    $2, %rdx                      # rdx = nl / 4
.L_matmul2_l_vec:
    testq   %rdx, %rdx
    jz      .L_matmul2_l_scalar
    vmovupd (%rax), %ymm3                 # load 4 C elements
    vmovupd (%rbp), %ymm4                 # load 4 D elements
    vfmadd231pd %ymm2, %ymm3, %ymm4       # D += tmp_ij * C
    vmovupd %ymm4, (%rbp)                 # store
    addq    $32, %rax
    addq    $32, %rbp
    decq    %rdx
    jmp     .L_matmul2_l_vec

    # Scalar remainder over l
.L_matmul2_l_scalar:
    movq    %r15, %rdx
    andq    $3, %rdx                      # rdx = nl % 4
    testq   %rdx, %rdx
    jz      .L_matmul2_j_next
.L_matmul2_l_scalar_loop:
    vmovsd  (%rax), %xmm3                 # load C
    vmulsd  %xmm2, %xmm3, %xmm3           # multiply by tmp_ij
    vaddsd  (%rbp), %xmm3, %xmm3          # add D
    vmovsd  %xmm3, (%rbp)                 # store
    addq    $8, %rax
    addq    $8, %rbp
    decq    %rdx
    jnz     .L_matmul2_l_scalar_loop

.L_matmul2_j_next:
    incq    %rsi
    jmp     .L_matmul2_j
.L_matmul2_j_end:
    incq    %rdi
    jmp     .L_matmul2_i
.L_matmul2_i_end:

    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
