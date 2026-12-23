.section .rodata
.align 32

.text
.align 16
.globl mm2
.type mm2, @function
mm2:
    # --- Prologue: Save callee-saved registers ---
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- Argument Loading (System V AMD64 ABI) ---
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl
    # XMM0=alpha, XMM1=beta
    # Stack args: [RBP+16]=tmp, [RBP+24]=A, [RBP+32]=B, [RBP+40]=C, [RBP+48]=D
    # (16 bytes of push %rbp + return address, then 5 pushes * 8 = 40 bytes offset from RBP? No.
    # Standard frame: push rbp (rsp-8), mov rsp, rbp.
    # Args on stack start at 16(%rbp) because 8(%rbp) is saved RBP, 0(%rbp) is return addr? No.
    # After push rbp; mov rsp, rbp:
    # 0(%rbp) = old rbp
    # 8(%rbp) = return address
    # 16(%rbp) = 1st stack arg (tmp)
    # 24(%rbp) = 2nd stack arg (A)
    # 32(%rbp) = 3rd stack arg (B)
    # 40(%rbp) = 4th stack arg (C)
    # 48(%rbp) = 5th stack arg (D)
    # Then we push rbx, r12, r13, r14, r15. RBP remains frame pointer.

    movq    %rdi, %r15          # r15 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r12          # r12 = nl

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (vector broadcast)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  (vector broadcast)

    movq    16(%rbp), %r11      # r11 = tmp
    movq    24(%rbp), %r10      # r10 = A
    movq    32(%rbp), %r9       # r9  = B
    movq    40(%rbp), %r8       # r8  = C
    movq    48(%rbp), %rbp      # rbp = D (reuse RBP, old RBP saved at 0(%rsp) initially, now at 0(%rbp)? No, we overwrite RBP register. Old RBP is at 0(%rbp) relative to *new* RBP? No.
    # We did: push rbp; mov rsp, rbp. Old RBP is at (%rbp). Return addr at 8(%rbp).
    # Stack args at 16, 24, 32, 40, 48(%rbp).
    # We load 48(%rbp) into RBP. This overwrites the frame pointer register.
    # This is fine as long as we don't need the frame pointer anymore. We access stack args via registers now.
    # But we must restore RBP at the end. We pop rbp at epilogue which expects old RBP at top of stack.
    # Current stack: [Saved R15][Saved R14][Saved R13][Saved R12][Saved RBX][Saved RBP][Ret Addr]
    # RSP points to Saved R15. Pop order: r15, r14, r13, r12, rbx, rbp.
    # This is correct.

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
    xorq    %rbx, %rbx          # rbx = i = 0
.L_loop_i:
    # ---- Stage 1: tmp[i][:] = alpha * A[i][:] * B[:,:] ----
    # tmp_row = tmp + i * nj * 8
    movq    %rbx, %rax
    imulq   %r14, %rax          # rax = i * nj
    leaq    (%r11, %rax, 8), %rdi   # rdi = tmp_row pointer

    # A_row = A + i * nk * 8
    movq    %rbx, %rax
    imulq   %r13, %rax          # rax = i * nk
    leaq    (%r10, %rax, 8), %rsi   # rsi = A_row pointer

    # Initialize tmp_row to 0
    vxorps  %ymm2, %ymm2, %ymm2     # ymm2 = 0
    xorq    %rax, %rax              # rax = j = 0
.L_clear_tmp_vec:
    cmpq    %r14, %rax
    jge     .L_clear_tmp_tail
    vmovupd %ymm2, (%rdi, %rax, 8)
    addq    $4, %rax
    jmp     .L_clear_tmp_vec
.L_clear_tmp_tail:
    cmpq    %r14, %rax
    je      .L_clear_tmp_done
    vmovsd  %xmm2, (%rdi, %rax, 8)
    incq    %rax
    cmpq    %r14, %rax
    je      .L_clear_tmp_done
    vmovsd  %xmm2, (%rdi, %rax, 8)
    incq    %rax
    cmpq    %r14, %rax
    je      .L_clear_tmp_done
    vmovsd  %xmm2, (%rdi, %rax, 8)
.L_clear_tmp_done:

    # K-loop (reduction dimension for tmp)
    xorq    %rdx, %rdx              # rdx = k = 0
.L_loop_k:
    cmpq    %r13, %rdx
    jge     .L_loop_k_end

    # Load A[i][k] and broadcast * alpha
    vmovsd  (%rsi, %rdx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3     # ymm3 = alpha * A[i][k]

    # B_row = B + k * nj * 8
    movq    %rdx, %rax
    imulq   %r14, %rax              # rax = k * nj
    leaq    (%r9, %rax, 8), %rcx    # rcx = B_row pointer

    # J-loop (columns of tmp/B)
    xorq    %rax, %rax              # rax = j = 0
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
    # D_row = D + i * nl * 8
    movq    %rbx, %rax
    imulq   %r12, %rax              # rax = i * nl
    leaq    (%rbp, %rax, 8), %rsi   # rsi = D_row pointer

    # Scale D_row by beta
    xorq    %rax, %rax              # rax = l = 0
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
    xorq    %rdx, %rdx              # rdx = j = 0
.L_loop_j_d:
    cmpq    %r14, %rdx
    jge     .L_loop_j_d_end

    # Load tmp[i][j] and broadcast
    vmovsd  (%rdi, %rdx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # C_row = C + j * nl * 8
    movq    %rdx, %rax
    imulq   %r12, %rax              # rax = j * nl
    leaq    (%r8, %rax, 8), %rcx    # rcx = C_row pointer

    # L-loop (columns of D/C)
    xorq    %rax, %rax              # rax = l = 0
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
