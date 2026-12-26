.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Load arguments (System V AMD64 ABI)
    # Integer registers: RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=tmp, R9=A
    # SSE registers:   XMM0=alpha, XMM1=beta
    # Stack:           8(%rsp_orig)=B, 16(%rsp_orig)=C, 24(%rsp_orig)=D
    # After 6 pushes (48 bytes), stack arguments are at:
    #   56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D
    # ------------------------------------------------------------
    movq    %rdi, %r13          # ni
    movq    %rsi, %r14          # nj
    movq    %rdx, %r15          # nk
    movq    %rcx, %rbx          # nl
    vmovapd %xmm0, %xmm2        # alpha
    vmovapd %xmm1, %xmm3        # beta
    movq    %r8, %r12           # tmp
    movq    %r9, %rbp           # A
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r8       # D (save for kernel 2)

    # ============================================================
    # Kernel 1: tmp = alpha * A * B
    #   A: ni x nk, B: nk x nj, tmp: ni x nj
    # ============================================================

    # Compute nj_aligned4 = nj & ~3 (multiple of 4)
    movq    %r14, %r9
    andq    $-4, %r9            # r9 = nj_aligned4

    xorq    %rdi, %rdi          # i = 0
.L_k1_i_loop:
    cmpq    %rdi, %r13
    jge     .L_k1_i_loop_end

    # rowA = A + i * nk
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    movq    %rax, %r8           # r8 = rowA (reuse r8)

    # rowTmp = tmp + i * nj
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    addq    %r12, %rcx          # rcx = rowTmp

    xorq    %rsi, %rsi          # j_block = 0
.L_k1_j_block_loop:
    cmpq    %rsi, %r9
    jge     .L_k1_j_block_loop_end

    # Zero accumulator (ymm4 holds 4 doubles)
    vxorpd  %ymm4, %ymm4, %ymm4

    xorq    %rdx, %rdx          # k = 0
.L_k1_k_loop:
    cmpq    %rdx, %r15
    jge     .L_k1_k_loop_end

    # Load A[i][k] and broadcast to ymm0
    vmovsd  (%r8,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B row pointer = B + k * nj
    movq    %rdx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax          # rax = B + k*nj

    # Load 4 doubles from B (columns j_block .. j_block+3)
    vmovupd (%rax,%rsi,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4

    incq    %rdx
    jmp     .L_k1_k_loop
.L_k1_k_loop_end:

    # Multiply accumulator by alpha
    vbroadcastsd %xmm2, %ymm0
    vmulpd  %ymm0, %ymm4, %ymm4

    # Store to tmp (4 columns)
    vmovupd %ymm4, (%rcx,%rsi,8)

    addq    $4, %rsi            # advance by 4 columns
    jmp     .L_k1_j_block_loop
.L_k1_j_block_loop_end:

    # Remainder columns (scalar, 1, 2, or 3 columns)
    movq    %r9, %rsi           # j = nj_aligned4
.L_k1_j_rem_loop:
    cmpq    %rsi, %r14
    jge     .L_k1_j_rem_loop_end

    vxorpd  %xmm4, %xmm4, %xmm4 # accumulator
    xorq    %rdx, %rdx
.L_k1_k_rem_loop:
    cmpq    %rdx, %r15
    jge     .L_k1_k_rem_loop_end

    vmovsd  (%r8,%rdx,8), %xmm0          # A[i][k]
    # B[k][j] = B[k*nj + j]
    movq    %rdx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  (%rax,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4

    incq    %rdx
    jmp     .L_k1_k_rem_loop
.L_k1_k_rem_loop_end:

    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rsi,8)

    incq    %rsi
    jmp     .L_k1_j_rem_loop
.L_k1_j_rem_loop_end:

    incq    %rdi
    jmp     .L_k1_i_loop
.L_k1_i_loop_end:

    # ============================================================
    # Kernel 2: D = beta * D + tmp * C
    #   tmp: ni x nj, C: nj x nl, D: ni x nl
    # ============================================================

    # Reload D base address
    movq    72(%rsp), %r8       # D

    # Compute nl_aligned4 = nl & ~3
    movq    %rbx, %r9
    andq    $-4, %r9            # r9 = nl_aligned4

    xorq    %rdi, %rdi          # i = 0
.L_k2_i_loop:
    cmpq    %rdi, %r13
    jge     .L_k2_i_loop_end

    # rowTmp = tmp + i * nj
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    addq    %r12, %rcx          # rcx = rowTmp

    # rowD = D + i * nl
    movq    %rdi, %rax
    imulq   %rbx, %rax
    addq    %r8, %rax           # rax = rowD

    xorq    %rsi, %rsi          # j_block = 0
.L_k2_j_block_loop:
    cmpq    %rsi, %r9
    jge     .L_k2_j_block_loop_end

    # Load 4 doubles from D (current values)
    vmovupd (%rax,%rsi,8), %ymm4

    # Multiply by beta
    vbroadcastsd %xmm3, %ymm0
    vmulpd  %ymm0, %ymm4, %ymm4

    xorq    %rdx, %rdx          # k = 0
.L_k2_k_loop:
    cmpq    %rdx, %r14
    jge     .L_k2_k_loop_end

    # Load tmp[i][k] and broadcast
    vmovsd  (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C row pointer = C + k * nl
    movq    %rdx, %r10
    imulq   %rbx, %r10
    addq    %r11, %r10          # r10 = C + k*nl

    # Load 4 doubles from C and accumulate
    vmovupd (%r10,%rsi,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4

    incq    %rdx
    jmp     .L_k2_k_loop
.L_k2_k_loop_end:

    # Store accumulator to D
    vmovupd %ymm4, (%rax,%rsi,8)

    addq    $4, %rsi
    jmp     .L_k2_j_block_loop
.L_k2_j_block_loop_end:

    # Remainder columns (scalar)
    movq    %r9, %rsi           # j = nl_aligned4
.L_k2_j_rem_loop:
    cmpq    %rsi, %rbx
    jge     .L_k2_j_rem_loop_end

    vmovsd  (%rax,%rsi,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4  # beta * D[i][j]

    xorq    %rdx, %rdx
.L_k2_k_rem_loop:
    cmpq    %rdx, %r14
    jge     .L_k2_k_rem_loop_end

    vmovsd  (%rcx,%rdx,8), %xmm0   # tmp[i][k]
    # C[k][j] = C[k*nl + j]
    movq    %rdx, %r10
    imulq   %rbx, %r10
    addq    %r11, %r10
    vmovsd  (%r10,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4

    incq    %rdx
    jmp     .L_k2_k_rem_loop
.L_k2_k_rem_loop_end:

    vmovsd  %xmm4, (%rax,%rsi,8)

    incq    %rsi
    jmp     .L_k2_j_rem_loop
.L_k2_j_rem_loop_end:

    incq    %rdi
    jmp     .L_k2_i_loop
.L_k2_i_loop_end:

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
