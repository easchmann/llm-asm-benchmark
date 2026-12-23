.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save dimensions (first 6 args in registers, 7th onwards on stack)
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    movq    %rdi, %rbx      # ni
    movq    %rsi, %r12      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r14      # nl
    movq    %r8,  %r15      # nm

    # Save pointers to E, F, G in the red zone (we don't call any function)
    movq    %r9, -8(%rsp)           # E
    movq    32(%rbp), %rax          # F (9th argument)
    movq    %rax, -16(%rsp)
    movq    56(%rbp), %rax          # G (12th argument)
    movq    %rax, -24(%rsp)

    # ============================================================
    # 1) E = A * B   (A: ni×nk, B: nk×nj, E: ni×nj)
    # ============================================================
    movq    16(%rbp), %rsi          # A base -> %rsi (will be A_row)
    movq    24(%rbp), %rdx          # B base -> %rdx
    movq    -8(%rsp), %rdi          # E base -> %rdi
    movq    %rdi, %r9               # E_row = E_base

    # Compute strides and vector limit, store in red zone
    movq    %r12, %rax
    salq    $3, %rax                # nj*8
    movq    %rax, -32(%rsp)         # nj8
    movq    %r13, %rax
    salq    $3, %rax                # nk*8
    movq    %rax, -40(%rsp)         # nk8
    movq    %r12, %rax
    andq    $-4, %rax               # nj_vec_limit = nj & ~3
    movq    %rax, -48(%rsp)

    xorq    %r11, %r11              # i = 0
.L1_i_loop:
    cmpq    %rbx, %r11
    jge     .L1_i_done

    xorq    %r10, %r10              # j_base = 0
.L1_j_vec_loop:
    cmpq    -48(%rsp), %r10
    jge     .L1_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xorq    %rcx, %rcx              # k = 0
    movq    %rdx, %r8               # B_row = B_base
.L1_k_loop:
    cmpq    %r13, %rcx
    jge     .L1_k_done

    vbroadcastsd  (%rsi,%rcx,8), %ymm1          # A[i][k]
    vmovupd       (%r8,%r10,8), %ymm2           # B[k][j_base:j_base+3]
    vfmadd231pd   %ymm2, %ymm1, %ymm0           # acc += A * B

    incq    %rcx
    addq    -32(%rsp), %r8        # B_row += nj8
    jmp     .L1_k_loop
.L1_k_done:
    vmovupd %ymm0, (%r9,%r10,8)   # store to E[i][j_base:j_base+3]
    addq    $4, %r10
    jmp     .L1_j_vec_loop

.L1_j_scalar:
    cmpq    %r12, %r10
    jge     .L1_j_done
.L1_j_scalar_loop:
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
    movq    %rdx, %r8
.L1_k_scalar_loop:
    cmpq    %r13, %rcx
    jge     .L1_k_scalar_done
    movsd   (%rsi,%rcx,8), %xmm1          # A[i][k]
    mulsd   (%r8,%r10,8), %xmm1           # * B[k][j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    addq    -32(%rsp), %r8
    jmp     .L1_k_scalar_loop
.L1_k_scalar_done:
    movsd   %xmm0, (%r9,%r10,8)           # E[i][j]
    incq    %r10
    cmpq    %r12, %r10
    jl      .L1_j_scalar_loop
.L1_j_done:

    incq    %r11
    addq    -40(%rsp), %rsi       # A_row += nk8
    addq    -32(%rsp), %r9        # E_row += nj8
    jmp     .L1_i_loop
.L1_i_done:

    # ============================================================
    # 2) F = C * D   (C: nj×nm, D: nm×nl, F: nj×nl)
    # ============================================================
    movq    40(%rbp), %rsi          # C base -> %rsi (C_row)
    movq    48(%rbp), %rdx          # D base -> %rdx
    movq    -16(%rsp), %rdi         # F base -> %rdi
    movq    %rdi, %r9               # F_row = F_base

    movq    %r14, %rax
    andq    $-4, %rax               # nl_vec_limit
    movq    %rax, -48(%rsp)

    xorq    %r11, %r11              # j = 0
.L2_j_loop:
    cmpq    %r12, %r11
    jge     .L2_j_done

    xorq    %r10, %r10              # l_base = 0
    movq    %rsi, %rsi              # C_row = C_base (already)
    movq    %rdi, %r9               # F_row = F_base
.L2_l_vec_loop:
    cmpq    -48(%rsp), %r10
    jge     .L2_l_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx              # m = 0
    movq    %rdx, %r8               # D_row = D_base
.L2_m_loop:
    cmpq    %r15, %rcx
    jge     .L2_m_done

    vbroadcastsd  (%rsi,%rcx,8), %ymm1          # C[j][m]
    vmovupd       (%r8,%r10,8), %ymm2           # D[m][l_base:l_base+3]
    vfmadd231pd   %ymm2, %ymm1, %ymm0

    incq    %rcx
    leaq    (%r8,%r14,8), %r8       # D_row += nl*8
    jmp     .L2_m_loop
.L2_m_done:
    vmovupd %ymm0, (%r9,%r10,8)
    addq    $4, %r10
    jmp     .L2_l_vec_loop

.L2_l_scalar:
    cmpq    %r14, %r10
    jge     .L2_l_done
.L2_l_scalar_loop:
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
    movq    %rdx, %r8
.L2_m_scalar_loop:
    cmpq    %r15, %rcx
    jge     .L2_m_scalar_done
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%r8,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    leaq    (%r8,%r14,8), %r8
    jmp     .L2_m_scalar_loop
.L2_m_scalar_done:
    movsd   %xmm0, (%r9,%r10,8)
    incq    %r10
    cmpq    %r14, %r10
    jl      .L2_l_scalar_loop
.L2_l_done:

    incq    %r11
    leaq    (%rsi,%r15,8), %rsi     # C_base += nm*8 (next row of C)
    leaq    (%rdi,%r14,8), %rdi     # F_base += nl*8 (next row of F)
    jmp     .L2_j_loop
.L2_j_done:

    # ============================================================
    # 3) G = E * F   (E: ni×nj, F: nj×nl, G: ni×nl)
    # ============================================================
    movq    -8(%rsp), %rsi          # E base -> %rsi (E_row)
    movq    -16(%rsp), %rdx         # F base -> %rdx
    movq    -24(%rsp), %rdi         # G base -> %rdi
    movq    %rdi, %r9               # G_row = G_base

    movq    %r14, %rax
    andq    $-4, %rax               # nl_vec_limit
    movq    %rax, -48(%rsp)

    xorq    %r11, %r11              # i = 0
.L3_i_loop:
    cmpq    %rbx, %r11
    jge     .L3_i_done

    xorq    %r10, %r10              # l_base = 0
    movq    %rsi, %rsi              # E_row = E_base
    movq    %rdi, %r9               # G_row = G_base
.L3_l_vec_loop:
    cmpq    -48(%rsp), %r10
    jge     .L3_l_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx              # j = 0
    movq    %rdx, %r8               # F_row = F_base
.L3_j_loop:
    cmpq    %r12, %rcx
    jge     .L3_j_done

    vbroadcastsd  (%rsi,%rcx,8), %ymm1          # E[i][j]
    vmovupd       (%r8,%r10,8), %ymm2           # F[j][l_base:l_base+3]
    vfmadd231pd   %ymm2, %ymm1, %ymm0

    incq    %rcx
    leaq    (%r8,%r14,8), %r8       # F_row += nl*8
    jmp     .L3_j_loop
.L3_j_done:
    vmovupd %ymm0, (%r9,%r10,8)
    addq    $4, %r10
    jmp     .L3_l_vec_loop

.L3_l_scalar:
    cmpq    %r14, %r10
    jge     .L3_l_done
.L3_l_scalar_loop:
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
    movq    %rdx, %r8
.L3_j_scalar_loop:
    cmpq    %r12, %rcx
    jge     .L3_j_scalar_done
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%r8,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    leaq    (%r8,%r14,8), %r8
    jmp     .L3_j_scalar_loop
.L3_j_scalar_done:
    movsd   %xmm0, (%r9,%r10,8)
    incq    %r10
    cmpq    %r14, %r10
    jl      .L3_l_scalar_loop
.L3_l_done:

    incq    %r11
    leaq    (%rsi,%r12,8), %rsi     # E_base += nj*8 (next row of E)
    leaq    (%rdi,%r14,8), %rdi     # G_base += nl*8 (next row of G)
    jmp     .L3_i_loop
.L3_i_done:

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
