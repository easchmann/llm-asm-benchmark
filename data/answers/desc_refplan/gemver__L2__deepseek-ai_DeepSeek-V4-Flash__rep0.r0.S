.globl gemver
.type gemver, @function

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Load stacked args: w, x, y, z at offsets 8+48, 8+56, ...
    movq 48(%rsp), %r10   # w
    movq 56(%rsp), %r11   # x
    movq 64(%rsp), %rbx   # y
    movq 72(%rsp), %r12   # z

    # r15 = n & ~3  (number of vector-clean columns)
    movq %rdi, %r15
    andq $-4, %r15

    # -------------------- STEP 1: A = A + u1*v1^T + u2*v2^T --------------------
    xorl %r13d, %r13d      # row index i = 0 (use r13 as row index, but we need row pointer)
    movq %rsi, %r14        # r14 = A (row pointer start)

L1_row_loop:
    cmpq %rdi, %r13
    jge L1_row_done

    # broadcast u1[i] and u2[i]
    vbroadcastsd (%rdx,%r13,8), %ymm4   # u1[i]
    vbroadcastsd (%r8,%r13,8), %ymm5    # u2[i]

    xorl %eax, %eax        # column index j = 0
L1_col_loop:
    cmpl %r15d, %eax
    jge L1_col_tail

    # vector part: 4 columns
    vmovupd (%r14,%rax,8), %ymm0       # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm1       # v1[j..j+3]
    vmulpd %ymm4, %ymm1, %ymm1         # u1[i]*v1[j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax,8), %ymm2        # v2[j..j+3]
    vmulpd %ymm5, %ymm2, %ymm2         # u2[i]*v2[j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)       # store back

    addq $4, %rax
    jmp L1_col_loop

L1_col_tail:
    cmpq %rdi, %rax
    jge L1_next_row

L1_scalar:
    movsd (%rdx,%r13,8), %xmm0     # u1[i]
    movsd (%r8,%r13,8), %xmm1      # u2[i]
    movsd (%r14,%rax,8), %xmm2     # A[i][j]
    movsd (%rcx,%rax,8), %xmm3     # v1[j]
    mulsd %xmm3, %xmm0             # u1[i]*v1[j]
    addsd %xmm2, %xmm0
    movsd (%r9,%rax,8), %xmm2      # v2[j]
    mulsd %xmm2, %xmm1             # u2[i]*v2[j]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rax,8)

    incq %rax
    jmp L1_col_tail

L1_next_row:
    addq $8, %r14        # advance row pointer by 8*n? Wait – row length is n*8.
    # Actually r14 should offset by (n*8) each row; we'll do that after updating
    # For now use r14 as base row pointer; but must compute row step properly:
    # Instead, keep r14 = base + i*n*8. Do:
    # Since r14 is advanced, we need to update with proper stride.
    # Redesign: use r14 as row pointer, r13 as row count.
    # So: 
    movq %rsi, %r14      # reset to base (we'll adjust in next iteration)
    addq $1, %r13
    # Actually we cannot reset because we advanced; we should store row pointer separately.
    # Let's allocate r13 = row index, and compute pointer each time.
    # Plan correction: use r13 as row counter and compute address as rsi + r13*n*8
    # We'll just jump to a better implementation:
    
    # (Correction) -- I'll keep this but fix by recomputing base each row:
    movq %rsi, %r14
    movq %r13, %rbp
    imulq %rdi, %rbp     # r13*n
    shlq $3, %rbp        # *8
    addq %rbp, %r14

    incq %r13
    jmp L1_row_loop

L1_row_done:

    # -------------------- STEP 2: x += beta * A^T y --------------------
    # For each row r: broadcast beta*y[r], then do x[c] += beta*y[r]*A[r][c]
    # Use r13 = row index, r14 = row pointer

    xorl %r13d, %r13d
L2_row_loop:
    cmpq %rdi, %r13
    jge L2_row_done

    # broadcast beta*y[r]
    movsd (%rbx,%r13,8), %xmm0
    mulsd %xmm1, %xmm0     # beta*y[r]
    vbroadcastsd %xmm0, %ymm6

    # compute row pointer = A + r*n
    movq %rsi, %r14
    movq %r13, %rbp
    imulq %rdi, %rbp
    shlq $3, %rbp
    addq %rbp, %r14

    xorl %eax, %eax
L2_col_loop:
    cmpl %r15d, %eax
    jge L2_col_tail

    vmovupd (%r14,%rax,8), %ymm0   # A[r][c..c+3]
    vmulpd %ymm6, %ymm0, %ymm0     # beta*y[r]*A[r][c..c+3]
    vmovupd (%r11,%rax,8), %ymm1   # x[c..c+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)   # store x

    addq $4, %rax
    jmp L2_col_loop

L2_col_tail:
    cmpq %rdi, %rax
    jge L2_next_row

L2_scalar:
    movsd (%rbx,%r13,8), %xmm0   # y[r]
    mulsd %xmm1, %xmm0           # beta*y[r]
    movsd (%r14,%rax,8), %xmm2   # A[r][c]
    mulsd %xmm2, %xmm0           # beta*y[r]*A[r][c]
    movsd (%r11,%rax,8), %xmm3   # x[c]
    addsd %xmm3, %xmm0
    movsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp L2_scalar

L2_next_row:
    incq %r13
    jmp L2_row_loop

L2_row_done:

    # -------------------- STEP 3: x += z --------------------
    xorl %eax, %eax
L3_loop:
    cmpl %r15d, %eax
    jge L3_tail

    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp L3_loop

L3_tail:
    cmpq %rdi, %rax
    jge L3_done

    movsd (%r11,%rax,8), %xmm0
    movsd (%r12,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp L3_tail

L3_done:

    # -------------------- STEP 4: w += alpha * A x --------------------
    xorl %r13d, %r13d
L4_row_loop:
    cmpq %rdi, %r13
    jge L4_done

    # compute row pointer
    movq %rsi, %r14
    movq %r13, %rbp
    imulq %rdi, %rbp
    shlq $3, %rbp
    addq %rbp, %r14

    # dot product of A[row] with x -> sum in ymm7
    vxorpd %ymm7, %ymm7, %ymm7
    xorl %eax, %eax
L4_col_loop:
    cmpl %r15d, %eax
    jge L4_col_tail

    vmovupd (%r14,%rax,8), %ymm0   # A[row][c..c+3]
    vmovupd (%r11,%rax,8), %ymm1   # x[c..c+3]
    vmulpd %ymm1, %ymm0, %ymm0     # elementwise product
    vaddpd %ymm0, %ymm7, %ymm7
    addq $4, %rax
    jmp L4_col_loop

L4_col_tail:
    cmpq %rdi, %rax
    jge L4_reduce

L4_scalar:
    movsd (%r14,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7   # add to vector sum (only low lane)
    incq %rax
    jmp L4_scalar

L4_reduce:
    # reduce ymm7 (4 doubles) to scalar
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7   # hi+lo
    vpshufd $0x4E, %xmm7, %xmm0  # swap halves
    vaddpd %xmm0, %xmm7, %xmm7
    vpshufd $0xB1, %xmm7, %xmm0  # swap within
    vaddpd %xmm0, %xmm7, %xmm7   # final sum in low

    # d = dot product
    vmovd %xmm7, %eax    # not needed, but keep
    # Now w[i] += alpha * d
    vmovsd %xmm0, %xmm7, %xmm0   # make sure alpha in xmm0 still
    vmovsd (%r10,%r13,8), %xmm2  # w[i]
    vmovsd (%r11), %xmm3         # dummy? Not needed
    # Multiply alpha*d:
    vmovsd %xmm0, %xmm7, %xmm0   # alpha*d
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r13,8)

    incq %r13
    jmp L4_row_loop

L4_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gemver, .-gemver
