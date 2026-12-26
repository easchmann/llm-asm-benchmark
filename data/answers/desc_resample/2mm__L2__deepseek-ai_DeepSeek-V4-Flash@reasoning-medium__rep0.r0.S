    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save pointers and dimensions on stack
    movq %r11, 0(%rsp)          # C pointer
    movq %r15, 8(%rsp)          # D pointer
    movq %rdi, 16(%rsp)         # ni
    movq %rsi, 24(%rsp)         # nj
    movq %rdx, 32(%rsp)         # nk
    movq %rcx, 40(%rsp)         # nl

    # Move registers to callee-saved
    movq %rdi, %rbx             # ni
    movq %rsi, %r12             # nj
    movq %rdx, %r13             # nk
    movq %rcx, %r14             # nl
    movq %r8, %rdx              # tmp (reuse rdx)
    movq %r9, %rsi              # A
    movq 16(%rbp), %r10         # B
    movq 24(%rbp), %r11         # C
    movq 32(%rbp), %r15         # D

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    # Matrix multiplication: tmp = alpha * A * B
    xorq %rdi, %rdi             # i = 0
    movq %rsi, %rcx             # A_ptr (row start)
    movq %rdx, %r8              # tmp_ptr (row start)

.L_outer_AB:
    cmpq %rbx, %rdi             # i < ni
    jge .L_end_AB

    # Number of full 4-element chunks in nj
    movq %r12, %rax
    shrq $2, %rax               # nj/4
    movq %rax, %r9              # chunk_count
    xorl %r11d, %r11d           # j0 = 0

.L_chunk_loop_AB:
    testq %r9, %r9
    jle .L_scalar_AB

    # Save ptrs for this chunk
    movq %rcx, %r15             # A_current = A_ptr
    # B_current = B + j0
    leaq (%r10,%r11,8), %r14    # use r14 as B_current (we still have nl in stack)
    
    vxorpd %ymm0, %ymm0, %ymm0 # sum = 0
    xorl %r8d, %r8d             # k = 0
    # stride for B: nj * 8
    movq %r12, %rax
    shlq $3, %rax               # nj * 8
    movq %rax, %r13             # save stride (will use r13 later? but we have nk in stack)

.L_k_loop_AB:
    cmpq 32(%rsp), %r8          # k < nk
    jge .L_k_done_AB

    # Load A[i][k]
    vmovsd (%r15), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # Load B[k][j0..j0+3]
    vmovupd (%r14), %ymm2

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $8, %r15               # A_current++
    addq %r13, %r14             # B_current += nj*8
    incq %r8
    jmp .L_k_loop_AB

.L_k_done_AB:
    # tmp[i][j0..j0+3] = alpha * sum
    vmulpd %ymm8, %ymm0, %ymm0
    movq %rdx, %rax             # tmp_ptr
    leaq (%rax,%r11,8), %rax    # tmp + j0
    vmovupd %ymm0, (%rax)

    addq $4, %r11               # j0 += 4
    decq %r9
    jmp .L_chunk_loop_AB

.L_scalar_AB:
    # Handle remainder j in scalar
    movq %r12, %rax
    andq $3, %rax               # remainder = nj % 4
    testq %rax, %rax
    je .L_next_i_AB

    movq %r11, %r13             # j0 (scalar start)
    leaq (%r15), %r14           # we'll use r15 for A_current? Actually A_ptr is in rcx
.L_scalar_j_AB:
    cmpq %r12, %r13             # j < nj
    jge .L_next_i_AB

    xorpd %xmm1, %xmm1          # sum = 0
    movq %rcx, %r15             # A_ptr
    xorl %r8d, %r8d             # k = 0
    # B index: B + k*nj + j
    # We'll compute B_current lazily
.L_scalar_k_AB:
    cmpq 32(%rsp), %r8          # k < nk
    jge .L_scalar_k_done_AB
    # A[i][k]
    vmovsd (%r15), %xmm2
    # B[k][j]
    movq 16(%rbp), %rax         # B
    movq %r8, %r9
    imulq %r12, %r9             # k * nj
    addq %r13, %r9              # + j
    vmovsd (%rax,%r9,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %r15
    incq %r8
    jmp .L_scalar_k_AB

.L_scalar_k_done_AB:
    vmulsd %xmm0, %xmm1, %xmm1  # alpha * sum (alpha is in xmm0? Actually alpha is in xmm8 but scalar alpha in xmm0)
    # Need alpha scalar - use xmm8 low
    vmovq %xmm0, %xmm2          # not correct; we have alpha broadcast in ymm8, low lane available
    # Better: use vmovsd from broadcast
    vmovsd %xmm8, %xmm2         # extract low lane
    vmulsd %xmm2, %xmm1, %xmm1
    # Store tmp[i][j]
    movq %rdx, %rax             # tmp_ptr
    leaq (%rax,%r13,8), %rax
    vmovsd %xmm1, (%rax)

    incq %r13
    jmp .L_scalar_j_AB

.L_next_i_AB:
    incq %rdi
    # Move A_ptr and tmp_ptr to next row
    movq 32(%rsp), %rax         # nk
    shlq $3, %rax
    addq %rax, %rcx             # A_ptr += nk*8
    movq 24(%rsp), %rax         # nj
    shlq $3, %rax
    addq %rax, %rdx             # tmp_ptr += nj*8
    jmp .L_outer_AB

.L_end_AB:
    # Now compute D = tmp * C + beta * D
    # Reload pointers
    movq %r8, %rdx              # tmp_ptr (start of tmp)
    movq 0(%rsp), %r11          # C base
    movq 8(%rsp), %r15          # D base

    xorq %rdi, %rdi             # i = 0
    movq %rdx, %rsi             # tmp_row = tmp_ptr
    movq %r15, %rdx             # D_row = D_ptr
    # Precompute strides
    movq 24(%rsp), %rax         # nj
    shlq $3, %rax
    movq %rax, 48(%rsp)         # nj*8
    movq 40(%rsp), %rax         # nl
    shlq $3, %rax
    movq %rax, 56(%rsp)         # nl*8

.L_outer_CD:
    cmpq 16(%rsp), %rdi         # i < ni
    jge .L_end_CD

    # Number of full 4-element chunks in nl
    movq 40(%rsp), %rax
    shrq $2, %rax
    movq %rax, %rcx             # chunk_count_l
    xorl %r11d, %r11d           # l0 = 0

.L_chunk_loop_CD:
    testq %rcx, %rcx
    jle .L_scalar_CD

    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    # tmp_current = tmp_row
    movq %rsi, %r14             # tmp_cur
    # C_current = C + l0
    leaq (%r11,%r11,1), %rax    # *2
    leaq (%r11,%rax,2), %rax    # *3
    addq %r11, %rax             # l0*4? Actually just l0*8 = 8*%r11
    shlq $3, %rax
    addq %r11, %rax             # But better: compute l0*8
    leaq 0(%r11,%r11,4), %rax   # l0*5? No.
    # Easier: imulq $8, %r11, %rax
    movq %r11, %rax
    shlq $3, %rax               # l0*8
    movq 0(%rsp), %r9           # C base
    addq %rax, %r9              # C + l0

    xorl %r8d, %r8d             # j = 0
    movq 48(%rsp), %rbx         # stride = nj*8 (we'll use for C row)

.L_j_loop_CD:
    cmpq 24(%rsp), %r8          # j < nj
    jge .L_j_done_CD

    # Load tmp[i][j]
    vmovsd (%r14), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # Load C[j][l0..l0+3]
    vmovupd (%r9), %ymm2

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $8, %r14               # tmp_cur++
    addq %rbx, %r9              # C_current += nj*8
    incq %r8
    jmp .L_j_loop_CD

.L_j_done_CD:
    # D[i][l0..l0+3] = sum + beta * D[i][l0..l0+3]
    movq %rdx, %rax             # D_row
    leaq 0(%r11,%r11,4), %rax   # this is wrong; compute l0*8
    movq %r11, %rax
    shlq $3, %rax
    addq %rdx, %rax             # D + l0
    vmovupd (%rax), %ymm2
    vmulpd %ymm9, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vmovupd %ymm0, (%rax)

    addq $4, %r11               # l0 += 4
    decq %rcx
    jmp .L_chunk_loop_CD

.L_scalar_CD:
    # Handle remainder l
    movq 40(%rsp), %rax
    andq $3, %rax               # remainder = nl % 4
    testq %rax, %rax
    je .L_next_i_CD

    movq %r11, %r13             # l = l0
.L_scalar_l_CD:
    cmpq 40(%rsp), %r13         # l < nl
    jge .L_next_i_CD

    xorpd %xmm1, %xmm1          # sum = 0
    movq %rsi, %r14             # tmp_cur = tmp_row
    xorl %r8d, %r8d             # j = 0
    # We'll compute C[j][l] on the fly
.L_scalar_j_CD:
    cmpq 24(%rsp), %r8          # j < nj
    jge .L_scalar_j_done_CD
    # tmp[i][j]
    vmovsd (%r14), %xmm2
    # C[j][l]
    movq 0(%rsp), %rax          # C base
    movq %r8, %r9
    imulq 40(%rsp), %r9         # j * nl
    addq %r13, %r9              # + l
    vmovsd (%rax,%r9,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %r14
    incq %r8
    jmp .L_scalar_j_CD

.L_scalar_j_done_CD:
    # D[i][l] = sum + beta * D[i][l]
    movq %rdx, %rax
    leaq (%rax,%r13,8), %rax    # D + l
    vmovsd (%rax), %xmm2
    vmulsd %xmm9, %xmm2, %xmm2  # beta * D
    vaddsd %xmm1, %xmm2, %xmm1
    vmovsd %xmm1, (%rax)

    incq %r13
    jmp .L_scalar_l_CD

.L_next_i_CD:
    incq %rdi
    # Move tmp_row and D_row to next row
    addq 48(%rsp), %rsi         # tmp_row += nj*8
    addq 56(%rsp), %rdx         # D_row += nl*8
    jmp .L_outer_CD

.L_end_CD:
    # Restore callee-saved registers and return
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
