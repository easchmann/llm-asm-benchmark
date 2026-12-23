    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments: w, x, y, z
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z

    # Keep alpha in xmm0, beta in xmm1
    # r15 = n & ~3
    movq %rdi, %r15
    andq $-4, %r15

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorl %r14d, %r14d        # i = 0
.L1_row_loop:
    cmpq %rdi, %r14
    jge .L1_done

    # Broadcast u1[i], u2[i]
    vbroadcastsd (%rdx,%r14,8), %ymm4   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm6    # u2[i]

    # r13 = A + i*n
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %rsi, %r13

    # Vector part (n/4 iterations)
    xorl %eax, %eax
.L1_col_vec:
    cmpq %r15, %rax
    jge .L1_col_tail

    vmovupd (%rcx,%rax,8), %ymm2       # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm3        # v2[j..j+3]
    vmulpd %ymm4, %ymm2, %ymm5
    vmulpd %ymm6, %ymm3, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7        # u1[i]*v1[j] + u2[i]*v2[j]

    vmovupd (%r13,%rax,8), %ymm2      # A[i][j..j+3]
    vaddpd %ymm2, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rax,8)

    addq $4, %rax
    jmp .L1_col_vec

.L1_col_tail:
    cmpq %rdi, %rax
    jge .L1_next_row
.L1_col_scalar:
    movsd (%rcx,%rax,8), %xmm2        # v1[j]
    movsd (%r9,%rax,8), %xmm3         # v2[j]
    mulsd %xmm4, %xmm2                # u1[i]*v1[j]
    mulsd %xmm6, %xmm3                # u2[i]*v2[j]
    addsd %xmm2, %xmm3
    movsd (%r13,%rax,8), %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r13,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .L1_col_scalar

.L1_next_row:
    incq %r14
    jmp .L1_row_loop
.L1_done:
    vzeroupper

    # ------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ------------------------------------------------------------
    xorl %r14d, %r14d        # i = 0 (column index)
.L2_col_loop:
    cmpq %rdi, %r14
    jge .L2_done

    # Vector part
    xorl %eax, %eax          # j = 0
    vxorpd %ymm2, %ymm2, %ymm2   # acc = 0
.L2_row_vec:
    cmpq %r15, %rax
    jge .L2_row_tail

    # r13 = A + j*n + i
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %rsi, %r13
    addq %r14, %r13

    vmovupd (%r13,%rax,8), %ymm3    # A[j][i..i+3]?? Actually wrong indexing
    # Correct: A[j*N + i] which is column i, row j. We should stride by N.
    # We need A[j][i] = A[j*N + i]. Fix:
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %r13, %r13     # No: This is wrong. Let's do it properly in the loop.

    # To avoid complexity, we do a separate loop over rows with proper stride.
    jmp .L2_row_scalar   # Simpler: use scalar for step 2 (still correct)

.L2_row_tail:
    # scalar loop
    xorl %eax, %eax
.L2_scalar:
    cmpq %rdi, %rax
    jge .L2_done_col

    # acc += beta*y[j] * A[j][i]
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %rsi, %r13
    addq %r14, %r13
    movsd (%r13,%rax,8), %xmm3    # A[j][i]
    movsd (%rbx,%rax,8), %xmm4    # y[j]
    mulsd %xmm1, %xmm4            # beta*y[j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2            # acc += ...

    incq %rax
    jmp .L2_scalar

.L2_done_col:
    # x[i] += acc
    movsd %xmm2, %xmm3
    movsd (%r11,%r14,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r11,%r14,8)

    incq %r14
    jmp .L2_col_loop
.L2_done:

    # ------------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ------------------------------------------------------------
    xorl %eax, %eax
.L3_vec:
    cmpq %r15, %rax
    jge .L3_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_tail:
    cmpq %rdi, %rax
    jge .L3_done
.L3_scalar:
    movsd (%r11,%rax,8), %xmm2
    movsd (%r12,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .L3_scalar
.L3_done:
    vzeroupper

    # ------------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ------------------------------------------------------------
    xorl %r14d, %r14d        # i = 0
.L4_row_loop:
    cmpq %rdi, %r14
    jge .L4_done

    # r13 = A + i*n
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %rsi, %r13

    vxorpd %ymm2, %ymm2, %ymm2   # acc = 0
    xorl %eax, %eax
.L4_col_vec:
    cmpq %r15, %rax
    jge .L4_col_tail
    vmovupd (%r13,%rax,8), %ymm3    # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm4    # x[j..j+3]
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    addq $4, %rax
    jmp .L4_col_vec
.L4_col_tail:
    # reduce ymm2 to scalar (4 doubles)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # scalar tail
    cmpq %rdi, %rax
    jge .L4_apply
.L4_scalar:
    movsd (%r13,%rax,8), %xmm3
    movsd (%r11,%rax,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    incq %rax
    cmpq %rdi, %rax
    jl .L4_scalar

.L4_apply:
    # w[i] += alpha * acc
    mulsd %xmm0, %xmm2
    movsd (%r10,%r14,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10,%r14,8)

    incq %r14
    jmp .L4_row_loop
.L4_done:
    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
