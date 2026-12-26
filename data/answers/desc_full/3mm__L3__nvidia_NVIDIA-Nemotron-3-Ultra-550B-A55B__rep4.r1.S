.globl mm3
.type mm3, @function
mm3:
    # System V AMD64 calling convention:
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
    # Stack: [return addr], A, B, F, C, D, G

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (7th through 12th)
    # After 6 pushes (48 bytes), stack layout:
    # 48(%rsp) = return address
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
    movq    56(%rsp), %r10      # A
    movq    64(%rsp), %r11      # B
    movq    72(%rsp), %r12      # F
    movq    80(%rsp), %r13      # C
    movq    88(%rsp), %r14      # D
    movq    96(%rsp), %r15      # G

    # Register assignment for Matmul 1: E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # RDI = ni, RSI = nj, RDX = nk, R9 = E, R10 = A, R11 = B
    # Scratch: RAX, RBX, RCX, R8, RBP, R12-R15

    # ------------------------------------------------------------------
    # Matmul 1: E = A * B
    # Use blocking for cache efficiency
    # Block sizes (tuned for L1 cache)
    movq    $64, %r8            # Block size for ni (MC)
    movq    $64, %rbp           # Block size for nj (NC)
    movq    $64, %rbx           # Block size for nk (KC)

    # We'll use a simple triple loop with vectorization for now
    # to ensure correctness first, then optimize

    xorq    %rax, %rax          # i = 0
.L_i_loop1:
    # Compute A_row_base = A + i * nk * 8
    movq    %rax, %rcx
    imulq   %rdx, %rcx
    leaq    (%r10, %rcx, 8), %r10   # A_row_base in r10

    # Compute E_row_base = E + i * nj * 8
    movq    %rax, %rcx
    imulq   %rsi, %rcx
    leaq    (%r9, %rcx, 8), %r9     # E_row_base in r9

    xorq    %rbx, %rbx          # j = 0
.L_j_loop1:
    # B_col_base = B + j * 8
    leaq    (%r11, %rbx, 8), %rcx

    vxorpd  %ymm0, %ymm0, %ymm0  # Clear 4 accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rcx, %rcx          # k = 0
.L_k_loop1:
    # Load 4 elements from A row
    vmovupd (%r10, %rcx, 8), %ymm4
    # Load 4 elements from B column (strided by nj*8)
    # We need to gather or load scalar - for now use scalar
    # Actually, let's use scalar for simplicity and correctness
    # Vectorized version would require transposing B or using gather
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jb      .L_k_loop1

    # Handle remainder
    subq    $4, %rcx
.L_k_loop1_rem:
    cmpq    %rdx, %rcx
    jae     .L_k_loop1_done
    movsd   (%r10, %rcx, 8), %xmm4
    movsd   (%r11, %rbx, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    %rsi, %rbx          # Move to next row in B column
    incq    %rcx
    jmp     .L_k_loop1_rem
.L_k_loop1_done:
    # Store result
    movsd   %xmm0, (%r9, %rbx, 8)
    # Reset rbx for next j
    subq    %rsi, %rbx
    incq    %rbx
    cmpq    %rsi, %rbx
    jne     .L_j_loop1

    incq    %rax
    cmpq    %rdi, %rax
    jne     .L_i_loop1

    # ------------------------------------------------------------------
    # Matmul 2: F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # RSI = nj, R8 = nm, RCX = nl, R13 = C, R14 = D, R12 = F

    xorq    %rax, %rax          # i = 0
.L_i_loop2:
    # C_row_base = C + i * nm * 8
    movq    %rax, %rbx
    imulq   %r8, %rbx
    leaq    (%r13, %rbx, 8), %r13   # C_row_base

    # F_row_base = F + i * nl * 8
    movq    %rax, %rbx
    imulq   %rcx, %rbx
    leaq    (%r12, %rbx, 8), %r12   # F_row_base

    xorq    %rbx, %rbx          # j = 0
.L_j_loop2:
    # D_col_base = D + j * 8
    leaq    (%r14, %rbx, 8), %rbp

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rbp, %rbp          # k = 0
.L_k_loop2:
    vmovupd (%r13, %rbp, 8), %ymm4
    addq    $4, %rbp
    cmpq    %r8, %rbp
    jb      .L_k_loop2

    subq    $4, %rbp
.L_k_loop2_rem:
    cmpq    %r8, %rbp
    jae     .L_k_loop2_done
    movsd   (%r13, %rbp, 8), %xmm4
    movsd   (%r14, %rbx, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    %rcx, %rbx          # Next row in D column
    incq    %rbp
    jmp     .L_k_loop2_rem
.L_k_loop2_done:
    movsd   %xmm0, (%r12, %rbx, 8)
    subq    %rcx, %rbx
    incq    %rbx
    cmpq    %rcx, %rbx
    jne     .L_j_loop2

    incq    %rax
    cmpq    %rsi, %rax
    jne     .L_i_loop2

    # ------------------------------------------------------------------
    # Matmul 3: G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # RDI = ni, RSI = nj, RCX = nl, R9 = E, R12 = F, R15 = G

    xorq    %rax, %rax          # i = 0
.L_i_loop3:
    # E_row_base = E + i * nj * 8
    movq    %rax, %rbx
    imulq   %rsi, %rbx
    leaq    (%r9, %rbx, 8), %r9

    # G_row_base = G + i * nl * 8
    movq    %rax, %rbx
    imulq   %rcx, %rbx
    leaq    (%r15, %rbx, 8), %r15

    xorq    %rbx, %rbx          # j = 0
.L_j_loop3:
    # F_col_base = F + j * 8
    leaq    (%r12, %rbx, 8), %rbp

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rbp, %rbp          # k = 0
.L_k_loop3:
    vmovupd (%r9, %rbp, 8), %ymm4
    addq    $4, %rbp
    cmpq    %rsi, %rbp
    jb      .L_k_loop3

    subq    $4, %rbp
.L_k_loop3_rem:
    cmpq    %rsi, %rbp
    jae     .L_k_loop3_done
    movsd   (%r9, %rbp, 8), %xmm4
    movsd   (%r12, %rbx, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    %rcx, %rbx          # Next row in F column
    incq    %rbp
    jmp     .L_k_loop3_rem
.L_k_loop3_done:
    movsd   %xmm0, (%r15, %rbx, 8)
    subq    %rcx, %rbx
    incq    %rbx
    cmpq    %rcx, %rbx
    jne     .L_j_loop3

    incq    %rax
    cmpq    %rdi, %rax
    jne     .L_i_loop3

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret

.size mm3, .-mm3
