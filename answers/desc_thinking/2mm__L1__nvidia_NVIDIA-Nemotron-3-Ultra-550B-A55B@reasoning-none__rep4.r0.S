.section .rodata
.align 32
.zero 32  # Zero constant for vxorps (though xorps is better)

.text
.align 16
.globl mm2
.type mm2, @function
mm2:
    # --- Prologue ---
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- Argument Loading (System V AMD64 ABI) ---
    # Integer/Pointer args: RDI, RSI, RDX, RCX, R8, R9
    # Stack args: 8(%rbp)=tmp, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=C, 40(%rbp)=D
    # FP args: XMM0=alpha, XMM1=beta

    movq    %rdi, %r15          # ni
    movq    %rsi, %r14          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r12          # nl

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (vector)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  (vector)

    movq    8(%rbp),  %r11      # tmp
    movq    16(%rbp), %r10      # A
    movq    24(%rbp), %r9       # B
    movq    32(%rbp), %r8       # C
    movq    40(%rbp), %rbp      # D (reuse RBP, old RBP saved on stack)

    # --- Early Exit Checks ---
    testq   %r15, %r15
    jle     .L_exit
    testq   %r14, %r14
    jle     .L_exit
    testq   %r13, %r13
    jle     .L_exit
    testq   %r12, %r12
    jle     .L_exit

    # --- Main Loop over i (rows of A, tmp, D) ---
    xorq    %rbx, %rbx          # i = 0
.L_loop_i:
    # ---- Stage 1: tmp[i][:] = alpha * A[i][:] * B[:,:] ----
    # tmp_row = tmp + i * nj
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r11, %rax, 8), %rdi       # RDI = tmp_row pointer

    # A_row = A + i * nk
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r10, %rax, 8), %rsi       # RSI = A_row pointer

    # Initialize tmp_row to 0
    vxorps  %ymm2, %ymm2, %ymm2         # YMM2 = 0
    xorq    %rax, %rax                  # j = 0
.L_clear_tmp_vec:
    cmpq    %r14, %rax
    jge     .L_clear_tmp_tail
    vmovupd %ymm2, (%rdi, %rax, 8)
    addq    $4, %rax
    jmp     .L_clear_tmp_vec
.L_clear_tmp_tail:
    # Scalar tail for tmp clear
    cmpq    %r14, %rax
    je      .L_clear_tmp_done
    movq    $0, (%rdi, %rax, 8)
    incq    %rax
    cmpq    %r14, %rax
    je      .L_clear_tmp_done
    movq    $0, (%rdi, %rax, 8)
    incq    %rax
    cmpq    %r14, %rax
    je      .L_clear_tmp_done
    movq    $0, (%rdi, %rax, 8)
.L_clear_tmp_done:

    # K-loop (reduction dimension for tmp)
    xorq    %rdx, %rdx                  # k = 0
.L_loop_k:
    cmpq    %r13, %rdx
    jge     .L_loop_k_end

    # Load A[i][k] and broadcast * alpha
    vmovsd  (%rsi, %rdx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3         # YMM3 = alpha * A[i][k]

    # B_row = B + k * nj
    movq    %rdx, %rax
    imulq   %r14, %rax
    leaq    (%r9, %rax, 8), %rcx        # RCX = B_row pointer

    # J-loop (columns of tmp/B)
    xorq    %rax, %rax                  # j = 0
.L_loop_j_k_vec:
    cmpq    %r14, %rax
    jge     .L_loop_j_k_tail
    vmovupd (%rcx, %rax, 8), %ymm4      # Load B[k][j:j+3]
    vmulpd  %ymm3, %ymm4, %ymm4         # Multiply by alpha*A_ik
    vaddpd  (%rdi, %rax, 8), %ymm4, %ymm4 # Add to tmp
    vmovupd %ymm4, (%rdi, %rax, 8)      # Store back
    addq    $4, %rax
    jmp     .L_loop_j_k_vec
.L_loop_j_k_tail:
    # Scalar tail for J-loop
    cmpq    %r14, %rax
    je      .L_loop_j_k_done
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdi, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rax, 8)
    incq    %rax
    cmpq    %r14, %rax
    je      .L_loop_j_k_done
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdi, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rax, 8)
    incq    %rax
    cmpq    %r14, %rax
    je      .L_loop_j_k_done
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdi, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rax, 8)
.L_loop_j_k_done:

    incq    %rdx
    jmp     .L_loop_k
.L_loop_k_end:

    # ---- Stage 2: D[i][:] = beta * D[i][:] + tmp[i][:] * C[:,:] ----
    # D_row = D + i * nl
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%rbp, %rax, 8), %rsi       # RSI = D_row pointer

    # Scale D_row by beta
    xorq    %rax, %rax                  # l = 0
.L_scale_d_vec:
    cmpq    %r12, %rax
    jge     .L_scale_d_tail
    vmovupd (%rsi, %rax, 8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %rax, 8)
    addq    $4, %rax
    jmp     .L_scale_d_vec
.L_scale_d_tail:
    cmpq    %r12, %rax
    je      .L_scale_d_done
    vmovsd  (%rsi, %rax, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    je      .L_scale_d_done
    vmovsd  (%rsi, %rax, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    je      .L_scale_d_done
    vmovsd  (%rsi, %rax, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
.L_scale_d_done:

    # J-loop over tmp columns / C rows
    xorq    %rdx, %rdx                  # j = 0
.L_loop_j_d:
    cmpq    %r14, %rdx
    jge     .L_loop_j_d_end

    # Load tmp[i][j] and broadcast
    vmovsd  (%rdi, %rdx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # C_row = C + j * nl
    movq    %rdx, %rax
    imulq   %r12, %rax
    leaq    (%r8, %rax, 8), %rcx        # RCX = C_row pointer

    # L-loop (columns of D/C)
    xorq    %rax, %rax                  # l = 0
.L_loop_l_vec:
    cmpq    %r12, %rax
    jge     .L_loop_l_tail
    vmovupd (%rcx, %rax, 8), %ymm4      # Load C[j][l:l+3]
    vmulpd  %ymm3, %ymm4, %ymm4         # Multiply by tmp[i][j]
    vaddpd  (%rsi, %rax, 8), %ymm4, %ymm4 # Add to D
    vmovupd %ymm4, (%rsi, %rax, 8)      # Store back
    addq    $4, %rax
    jmp     .L_loop_l_vec
.L_loop_l_tail:
    cmpq    %r12, %rax
    je      .L_loop_l_done
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rsi, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    je      .L_loop_l_done
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rsi, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    je      .L_loop_l_done
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rsi, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
.L_loop_l_done:

    incq    %rdx
    jmp     .L_loop_j_d
.L_loop_j_d_end:

    # Next i
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L_loop_i

.L_exit:
    # --- Epilogue ---
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
