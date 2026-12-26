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

    # Stack layout after pushes and sub:
    # rsp+0: padding
    # rsp+8: saved r15
    # rsp+16: saved r14
    # rsp+24: saved r13
    # rsp+32: saved r12
    # rsp+40: saved rbp
    # rsp+48: saved rbx
    # rsp+56: return address
    # rsp+64: w
    # rsp+72: x
    # rsp+80: y
    # rsp+88: z
    
    movq 64(%rsp), %r10   # w
    movq 72(%rsp), %r11   # x
    movq 80(%rsp), %rbx   # y
    movq 88(%rsp), %r12   # z

    # r15 = n & ~3
    movq %rdi, %r15
    andq $-4, %r15

    # -------------------- STEP 1: A = A + u1*v1^T + u2*v2^T --------------------
    xorl %r13d, %r13d      # row index i = 0
    movq %rsi, %r14        # row pointer for A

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
    # Advance row pointer: r14 += 8*n
    movq %rdi, %rbp
    shlq $3, %rbp
    addq %rbp, %r14
    incq %r13
    jmp L1_row_loop

L1_row_done:

    # -------------------- STEP 2: x += beta * A^T y --------------------
    xorl %r13d, %r13d
L2_row_loop:
    cmpq %rdi, %r13
    jge L2_row_done

    # compute row pointer: A + r*n*8
    movq %rsi, %r14
    movq %r13, %rbp
    imulq %rdi, %rbp
    shlq $3, %rbp
    addq %rbp, %r14

    # broadcast beta*y[r]
    movsd (%rbx,%r13,8), %xmm0
    mulsd %xmm1, %xmm0     # beta*y[r]
    vbroadcastsd %xmm0, %ymm6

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
    # Preserve alpha in xmm0 across the loop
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
    vaddsd %xmm0, %xmm7, %xmm7
    incq %rax
    jmp L4_scalar

L4_reduce:
    # reduce ymm7 (4 doubles) to scalar in xmm7[0]
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vpshufd $0x4E, %xmm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vpshufd $0xB1, %xmm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7

    # Compute alpha * dot_product
    # Move alpha from xmm0's low to xmm0 (it's already there)
    # xmm0 still contains alpha
    # xmm7[0] = dot product
    vmovsd %xmm7, %xmm0, %xmm0   # alpha * dot (scalar in xmm0)
    
    # w[i] += alpha * dot
    movsd (%r10,%r13,8), %xmm2   # w[i]
    vaddsd %xmm2, %xmm0, %xmm0
    movsd %xmm0, (%r10,%r13,8)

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
