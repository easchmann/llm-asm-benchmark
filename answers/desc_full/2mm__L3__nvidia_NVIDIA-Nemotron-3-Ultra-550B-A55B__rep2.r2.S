.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and load arguments
    # ------------------------------------------------------------
    # Arguments (System V AMD64 ABI):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    #   xmm0 = alpha, xmm1 = beta
    #   r8 = tmp, r9 = A
    #   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
    #
    # Callee-saved registers: rbx, rbp, r12, r13, r14, r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r15       # r15 = ni
    movq    %rsi, %r14       # r14 = nj
    movq    %rdx, %r13       # r13 = nk
    movq    %rcx, %r12       # r12 = nl
    movq    %r8,  %rbx       # rbx = tmp
    movq    %r9,  %rbp       # rbp = A

    # Load B, C, D from stack (after 6 pushes, rsp offset = 48)
    movq    56(%rsp), %r11   # r11 = B
    movq    64(%rsp), %r10   # r10 = C
    movq    72(%rsp), %r9    # r9  = D

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm3   # ymm3 = alpha
    vbroadcastsd %xmm1, %ymm4   # ymm4 = beta

    # ------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # Loop order: i -> j (vectorized by 4) -> k
    # ------------------------------------------------------------
    # Registers used:
    #   r15 = ni, r14 = nj, r13 = nk
    #   rbx = tmp base, rbp = A base, r11 = B base
    #   rdi = i, rsi = A_row, rdx = tmp_row
    #   rcx = j (multiple of 4), r8 = nj4, rax = nj8
    #   r9  = B_ptr (temporary), r10 = k counter (temporary)
    #   ymm0 = accumulator, ymm1 = broadcast A, ymm2 = B vector, ymm5 = temp product
    #   ymm3 = alpha

    # Save C and D bases (r10, r9) to free them for temporary use
    pushq   %r10
    pushq   %r9

    # Compute nj4 = nj & -4, nj8 = nj * 8
    movq    %r14, %r8
    andq    $-4, %r8            # r8 = nj4
    movq    %r14, %rax
    shlq    $3, %rax            # rax = nj8

    # Initialize i = 0, A_row = A, tmp_row = tmp
    xorq    %rdi, %rdi          # i = 0
    movq    %rbp, %rsi          # A_row = A
    movq    %rbx, %rdx          # tmp_row = tmp

.L_i1_loop:
    cmpq    %r15, %rdi
    jge     .L_first_mul_end

    # Vectorized j loop (step 4)
    xorq    %rcx, %rcx          # j = 0

.L_j1_vec_loop:
    cmpq    %r8, %rcx
    jge     .L_j1_rem_loop

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    leaq    (%r11, %rcx, 8), %r9    # B_ptr = B + j*8 (k=0)
    xorq    %r10, %r10              # k = 0

.L_k1_loop:
    cmpq    %r13, %r10
    jge     .L_k1_end

    vbroadcastsd (%rsi, %r10, 8), %ymm1   # ymm1 = A[i][k]
    vmovupd (%r9), %ymm2                  # ymm2 = B[k][j:j+3] (unaligned load)
    vmulpd  %ymm1, %ymm2, %ymm5           # ymm5 = ymm1 * ymm2
    vaddpd  %ymm5, %ymm0, %ymm0           # accumulator += ymm5

    addq    %rax, %r9               # B_ptr += nj8
    incq    %r10
    jmp     .L_k1_loop

.L_k1_end:
    vmulpd  %ymm3, %ymm0, %ymm0     # multiply by alpha
    vmovupd %ymm0, (%rdx, %rcx, 8)  # store to tmp[i][j:j+3] (unaligned store)

    addq    $4, %rcx
    jmp     .L_j1_vec_loop

# Remainder loop for j (scalar)
.L_j1_rem_loop:
    cmpq    %r14, %rcx
    jge     .L_i1_next

    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator = 0
    xorq    %r10, %r10              # k = 0
    leaq    (%r11, %rcx, 8), %r9    # B_ptr = B + j*8 (k=0)

.L_k1_rem_loop:
    cmpq    %r13, %r10
    jge     .L_k1_rem_end

    vmovsd  (%rsi, %r10, 8), %xmm1      # A[i][k]
    vmulsd  (%r9), %xmm1, %xmm1         # xmm1 *= B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0         # accumulator +=

    addq    %rax, %r9               # B_ptr += nj8
    incq    %r10
    jmp     .L_k1_rem_loop

.L_k1_rem_end:
    vmulsd  %xmm3, %xmm0, %xmm0     # multiply by alpha (low 64 bits of ymm3)
    vmovsd  %xmm0, (%rdx, %rcx, 8)  # store to tmp[i][j]

    incq    %rcx
    jmp     .L_j1_rem_loop

# Advance to next i
.L_i1_next:
    leaq    (%rsi, %r13, 8), %rsi   # A_row += nk*8
    leaq    (%rdx, %r14, 8), %rdx   # tmp_row += nj*8
    incq    %rdi
    jmp     .L_i1_loop

.L_first_mul_end:
    # Restore C and D bases
    popq    %r9     # r9 = D
    popq    %r10    # r10 = C

    # ------------------------------------------------------------
    # Second multiplication: D = beta*D + tmp*C
    # D (ni x nl) = beta*D + tmp (ni x nj) * C (nj x nl)
    # Loop order: i -> l (vectorized by 4) -> j
    # ------------------------------------------------------------
    # Registers used:
    #   r15 = ni, r14 = nj, r12 = nl
    #   rbx = tmp base, r10 = C base, r9 = D base
    #   rdi = i, rsi = tmp_row, rdx = D_row
    #   rcx = l (multiple of 4), r8 = nl4, rax = nl8
    #   r11 = nj8 (tmp row stride), r13 = j counter, rbp = C_ptr
    #   ymm0 = accumulator, ymm1 = broadcast tmp, ymm2 = C vector, ymm5 = temp product
    #   ymm4 = beta

    # Compute nl4 = nl & -4, nl8 = nl * 8, nj8 = nj * 8
    movq    %r12, %r8
    andq    $-4, %r8            # r8 = nl4
    movq    %r12, %rax
    shlq    $3, %rax            # rax = nl8
    movq    %r14, %r11
    shlq    $3, %r11            # r11 = nj8

    # Initialize i = 0, tmp_row = tmp, D_row = D
    xorq    %rdi, %rdi          # i = 0
    movq    %rbx, %rsi          # tmp_row = tmp
    movq    %r9, %rdx           # D_row = D

.L_i2_loop:
    cmpq    %r15, %rdi
    jge     .L_second_mul_end

    # Vectorized l loop (step 4)
    xorq    %rcx, %rcx          # l = 0

.L_l2_vec_loop:
    cmpq    %r8, %rcx
    jge     .L_l2_rem_loop

    vmovupd (%rdx, %rcx, 8), %ymm0    # load D[i][l:l+3] (unaligned load)
    vmulpd  %ymm4, %ymm0, %ymm0       # ymm0 = beta * D

    # Inner loop over j
    xorq    %r13, %r13          # j = 0
    leaq    (%r10, %rcx, 8), %rbp   # C_ptr = C + l*8

.L_j2_loop:
    cmpq    %r14, %r13
    jge     .L_j2_end

    vbroadcastsd (%rsi, %r13, 8), %ymm1   # ymm1 = tmp[i][j]
    vmovupd (%rbp), %ymm2                 # ymm2 = C[j][l:l+3] (unaligned load)
    vmulpd  %ymm1, %ymm2, %ymm5           # ymm5 = ymm1 * ymm2
    vaddpd  %ymm5, %ymm0, %ymm0           # accumulator += ymm5

    addq    %rax, %rbp              # C_ptr += nl8
    incq    %r13
    jmp     .L_j2_loop

.L_j2_end:
    vmovupd %ymm0, (%rdx, %rcx, 8)  # store to D[i][l:l+3] (unaligned store)

    addq    $4, %rcx
    jmp     .L_l2_vec_loop

# Remainder loop for l (scalar)
.L_l2_rem_loop:
    cmpq    %r12, %rcx
    jge     .L_i2_next

    vmovsd  (%rdx, %rcx, 8), %xmm0      # load D[i][l]
    vmulsd  %xmm4, %xmm0, %xmm0         # xmm0 = beta * D

    xorq    %r13, %r13          # j = 0
    leaq    (%r10, %rcx, 8), %rbp   # C_ptr = C + l*8

.L_j2_rem_loop:
    cmpq    %r14, %r13
    jge     .L_j2_rem_end

    vmovsd  (%rsi, %r13, 8), %xmm1      # tmp[i][j]
    vmulsd  (%rbp), %xmm1, %xmm1        # xmm1 *= C[j][l]
    vaddsd  %xmm1, %xmm0, %xmm0         # accumulator +=

    addq    %rax, %rbp              # C_ptr += nl8
    incq    %r13
    jmp     .L_j2_rem_loop

.L_j2_rem_end:
    vmovsd  %xmm0, (%rdx, %rcx, 8)  # store to D[i][l]

    incq    %rcx
    jmp     .L_l2_rem_loop

# Advance to next i
.L_i2_next:
    addq    %r11, %rsi           # tmp_row += nj8
    addq    %rax, %rdx           # D_row += nl8
    incq    %rdi
    jmp     .L_i2_loop

.L_second_mul_end:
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
