.text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # void mm2(long ni, long nj, long nk, long nl,
    #          double alpha, double beta,
    #          double *tmp, const double *A, const double *B,
    #          const double *C, double *D)
    # ------------------------------------------------------------
    # System V AMD64 calling convention:
    #   RDI = ni, RSI = nj, RDX = nk, RCX = nl
    #   XMM0 = alpha, XMM1 = beta
    #   R8 = tmp, R9 = A
    #   Stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
    # ------------------------------------------------------------

    # Load stack arguments (B, C, D)
    mov     8(%rsp), %r10          # B
    mov     16(%rsp), %r11         # C
    mov     24(%rsp), %r12         # D

    # Save nl, nk, nj, ni into callee-saved registers
    mov     %rcx, %rbx             # nl -> rbx
    mov     %rdx, %r15             # nk -> r15
    mov     %rsi, %r14             # nj -> r14
    mov     %rdi, %r13             # ni -> r13

    # Preserve callee-saved registers we will modify
    push    %rbx
    push    %rbp
    push    %r11
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp               # align stack to 16 bytes (7*8=56 +8=64)

    # Broadcast alpha to YMM0 (vector of 4 doubles)
    vbroadcastsd %xmm0, %ymm0

    # Compute strides (in bytes)
    mov     %r15, %rdx
    shl     $3, %rdx               # nk_stride = nk*8
    mov     %r14, %rsi
    shl     $3, %rsi               # nj_stride = nj*8
    mov     %rbx, %rdi
    shl     $3, %rdi               # nl_stride = nl*8

    # Initialize row pointers for first kernel
    mov     %r9, %rax              # rowA = A
    mov     %r8, %r11              # rowTmp = tmp   (r11 is callee-saved but saved on stack)

    # ============================================================
    # First kernel: tmp = alpha * A * B
    #   A: ni x nk, B: nk x nj, tmp: ni x nj
    # ============================================================
.i_loop:
    test    %r13, %r13
    jz      .kernel1_done

    # Loop over columns of tmp in chunks of 4 (32 bytes)
    mov     %r14, %rbp
    shr     $2, %rbp               # nj_div4 = nj/4
    xor     %rcx, %rcx             # byte offset = 0

.chunk_loop:
    test    %rbp, %rbp
    jz      .remainder_loop

    vxorpd  %ymm1, %ymm1, %ymm1    # accumulator = 0

    lea     (%r10, %rcx), %r9      # B_pointer = B + byte_offset

    xor     %r8, %r8               # k = 0

.k_loop:
    # Load A[i,k], broadcast, multiply by alpha
    vmovsd  (%rax, %r8, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2    # ymm2 = alpha * A[i,k]

    # Load 4 doubles from B[k, j_chunk]
    vmovupd (%r9), %ymm3

    # FMA emulation: accum += ymm2 * ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    add     %rsi, %r9              # B_pointer += nj_stride
    inc     %r8
    cmp     %r15, %r8
    jl      .k_loop

    # Store accumulator to tmp
    vmovupd %ymm1, (%r11, %rcx)

    add     $32, %rcx              # next chunk (32 bytes)
    dec     %rbp
    jnz     .chunk_loop

.remainder_loop:
    # Handle remaining columns (nj % 4)
    mov     %r14, %rbp
    and     $3, %rbp
    test    %rbp, %rbp
    jz      .next_row

    # base_B = B + byte_offset, base_tmp = rowTmp + byte_offset
    lea     (%r10, %rcx), %rdi     # base_B
    lea     (%r11, %rcx), %r12     # base_tmp (r12 saved on stack)
    xor     %r8, %r8               # column index = 0

.rem_col_loop:
    lea     (%rdi, %r8, 8), %r9    # B_pointer for this column
    lea     (%r12, %r8, 8), %r10   # tmp_pointer for this column
    vxorpd  %xmm4, %xmm4, %xmm4    # sum = 0
    xor     %rbx, %rbx             # k = 0 (use rbx as k counter, nl not needed here)

.rem_k_loop:
    vmovsd  (%rax, %rbx, 8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5    # a * alpha
    vmovsd  (%r9), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5    # (a*alpha) * b
    vaddsd  %xmm5, %xmm4, %xmm4    # sum += ...
    add     %rsi, %r9              # B_pointer += nj_stride
    inc     %rbx
    cmp     %r15, %rbx
    jl      .rem_k_loop

    vmovsd  %xmm4, (%r10)          # store to tmp
    inc     %r8
    dec     %rbp
    jnz     .rem_col_loop

.next_row:
    add     %rdx, %rax             # rowA += nk_stride
    add     %rsi, %r11             # rowTmp += nj_stride
    dec     %r13
    jnz     .i_loop

.kernel1_done:
    # ------------------------------------------------------------
    # Restore registers needed for second kernel
    # Stack layout (RSP after sub $8):
    #   0(%rsp)  = padding
    #   8(%rsp)  = r15
    #   16(%rsp) = r14
    #   24(%rsp) = r13 (ni)
    #   32(%rsp) = r12 (D base)
    #   40(%rsp) = r11 (C base)
    #   48(%rsp) = rbp
    #   56(%rsp) = rbx (nl)
    # ------------------------------------------------------------
    mov     24(%rsp), %r13         # ni
    mov     32(%rsp), %r12         # D base
    mov     40(%rsp), %r11         # C base
    mov     56(%rsp), %rbx         # nl (restore because we used rbx as k counter)

    # r14 = nj, r15 = nk already correct
    # r8 = tmp base (unchanged)
    # rsi = nj_stride, rdi = nl_stride, rdx = nk_stride

    # Broadcast beta to YMM0 (overwrite alpha)
    vbroadcastsd %xmm1, %ymm0

    # Initialize row pointers for second kernel
    mov     %r8, %rax              # rowTmp = tmp
    # r12 already holds D base, will use as rowD

    # ============================================================
    # Second kernel: D = beta * D + tmp * C
    #   tmp: ni x nj, C: nj x nl, D: ni x nl
    # ============================================================
.i_loop2:
    test    %r13, %r13
    jz      .kernel2_done

    mov     %rbx, %rbp
    shr     $2, %rbp               # nl_div4 = nl/4
    xor     %rcx, %rcx             # byte offset = 0

.chunk_loop2:
    test    %rbp, %rbp
    jz      .remainder_loop2

    # Load D chunk, multiply by beta
    vmovupd (%r12, %rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = beta * D_chunk

    lea     (%r11, %rcx), %r10     # C_pointer = C + byte_offset

    xor     %r15, %r15             # k = 0

.k_loop2:
    # Load tmp[i,k], broadcast
    vmovsd  (%rax, %r15, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load 4 doubles from C[k, j_chunk]
    vmovupd (%r10), %ymm3

    # FMA emulation: ymm1 += ymm2 * ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    add     %rdi, %r10             # C_pointer += nl_stride
    inc     %r15
    cmp     %r14, %r15
    jl      .k_loop2

    # Store to D
    vmovupd %ymm1, (%r12, %rcx)

    add     $32, %rcx
    dec     %rbp
    jnz     .chunk_loop2

.remainder_loop2:
    mov     %rbx, %rbp
    and     $3, %rbp
    test    %rbp, %rbp
    jz      .next_row2

    lea     (%r11, %rcx), %r10     # base_C
    lea     (%r12, %rcx), %r9      # base_D
    xor     %r8, %r8               # column index

.rem_col_loop2:
    lea     (%r10, %r8, 8), %r11   # C_pointer
    lea     (%r9, %r8, 8), %rdx    # D_pointer
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4    # beta * D
    vxorpd  %xmm5, %xmm5, %xmm5    # sum = 0
    xor     %r15, %r15             # k = 0

.rem_k_loop2:
    vmovsd  (%rax, %r15, 8), %xmm6
    vmovsd  (%r11), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    add     %rdi, %r11
    inc     %r15
    cmp     %r14, %r15
    jl      .rem_k_loop2

    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx)

    inc     %r8
    dec     %rbp
    jnz     .rem_col_loop2

.next_row2:
    add     %rsi, %rax             # rowTmp += nj_stride
    add     %rdi, %r12             # rowD   += nl_stride
    dec     %r13
    jnz     .i_loop2

.kernel2_done:
    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %r11
    pop     %rbp
    pop     %rbx
    ret
