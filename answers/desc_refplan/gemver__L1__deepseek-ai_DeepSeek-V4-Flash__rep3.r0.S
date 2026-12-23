    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack to 16 bytes (after 5 pushes = 40, +8 = 48)

    # Load stack args
    movq    48(%rsp), %r10         # w
    movq    56(%rsp), %r11         # x
    movq    64(%rsp), %rbx         # y
    movq    72(%rsp), %r12         # z

    # Save alpha, beta
    vmovapd %xmm0, %xmm8           # alpha (callee-saved ymm8-15 not used, but xmm8 is volatile; better keep in xmm registers we control)
    vmovapd %xmm1, %xmm9           # beta

    # r15 = n & ~3 (for vector loop)
    movq    %rdi, %r15
    andq    $-4, %r15

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r14d, %r14d           # i = 0
    movq    %rsi, %r13             # r13 = A (row pointer)
.L1_outer:
    cmpq    %rdi, %r14             # i < n?
    jge     .L1_done

    # Load u1[i], u2[i] and broadcast
    vbroadcastsd (%rdx,%r14,8), %ymm4   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm5    # u2[i]

    xorl    %eax, %eax             # j = 0
    cmpq    %r15, %rax
    jge     .L1_tail

.L1_vec:
    vmovupd (%rcx,%rax,8), %ymm2       # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm3        # v2[j..j+3]
    vmovupd (%r13,%rax,8), %ymm0       # A[i][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2        # u1[i]*v1[j]
    vmulpd  %ymm5, %ymm3, %ymm3        # u2[i]*v2[j]
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L1_vec

.L1_tail:
    cmpq    %rdi, %rax
    jge     .L1_next_row
.L1_scalar:
    movsd   (%rcx,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm1
    addsd   (%r13,%rax,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_scalar

.L1_next_row:
    addq    $1, %r14
    addq    %rdi, %r13              # r13 += n (advance row)
    jmp     .L1_outer
.L1_done:

    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]  (A^T * y)
    xorl    %eax, %eax              # column index = 0
    movq    %r11, %r13              # r13 = x (we reuse r13)
    # Zero x in place? no, accumulate: for each i, x[i] = x[i] + beta * sum_j
    # We'll do: for each col c: initialize sum = 0, then for each row r: sum += A[r][c]*y[r]; then x[c] += beta*sum
    # Use ymm2 as accumulator for vector part (4 columns at once?)
    # Simpler: for each c, compute scalar sum and add.
    # But we can vectorize over rows: for each c, sum_j A[j][c]*y[j] using ymm.
    # Let's do vector outer: for each c, loop over rows.

    vmovapd %xmm9, %xmm7            # beta

.L2_col_init:
    cmpq    %rdi, %rax
    jge     .L2_done

    # Compute sum for column rax: sum = sum over r A[r,n*rax?] using row pointer
    xorl    %r14d, %r14d            # row index
    pxor    %xmm6, %xmm6            # sum = 0
    movq    %rsi, %r13              # r13 = A

.L2_row_loop:
    cmpq    %rdi, %r14
    jge     .L2_finish_col
    movsd   (%rbx,%r14,8), %xmm0    # y[r]
    mulsd   (%r13,%rax,8), %xmm0    # y[r]*A[r][c]
    addsd   %xmm0, %xmm6
    addq    %rdi, %r13              # next row
    incq    %r14
    jmp     .L2_row_loop

.L2_finish_col:
    mulsd   %xmm7, %xmm6            # beta * sum
    addsd   (%r11,%rax,8), %xmm6    # x[c] += beta*sum
    movsd   %xmm6, (%r11,%rax,8)
    incq    %rax
    jmp     .L2_col_init
.L2_done:

    # Step 3: x[i] += z[i]
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jge     .L3_tail
.L3_vec:
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L3_vec
.L3_tail:
    cmpq    %rdi, %rax
    jge     .L3_done
.L3_scalar:
    movsd   (%r12,%rax,8), %xmm0
    addsd   (%r11,%rax,8), %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L3_scalar
.L3_done:

    # Step 4: w[i] += alpha * sum_j A[i][j]*x[j]
    xorl    %r14d, %r14d            # i = 0
    movq    %rsi, %r13              # r13 = A (row pointer)

.L4_outer:
    cmpq    %rdi, %r14
    jge     .L4_done

    # Compute dot product: sum of A[i][j]*x[j]
    xorl    %eax, %eax
    vxorpd  %ymm6, %ymm6, %ymm6     # vector sum
    cmpq    %r15, %rax
    jge     .L4_tail

.L4_vec:
    vmovupd (%r13,%rax,8), %ymm0    # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm1    # x[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L4_vec

    # Reduce ymm6 to a scalar in xmm6
    vhaddpd %ymm6, %ymm6, %ymm6
    vperm2f128 $1, %ymm6, %ymm6, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6
    # now ymm6 contains sum in lower lane
    vmovapd %xmm6, %xmm6

.L4_tail:
    cmpq    %rdi, %rax
    jge     .L4_finish_row
.L4_scalar:
    movsd   (%r13,%rax,8), %xmm0
    mulsd   (%r11,%rax,8), %xmm0
    addsd   %xmm0, %xmm6
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4_scalar

.L4_finish_row:
    mulsd   %xmm8, %xmm6            # alpha * dot
    addsd   (%r10,%r14,8), %xmm6    # + w[i]
    movsd   %xmm6, (%r10,%r14,8)
    incq    %r14
    addq    %rdi, %r13
    jmp     .L4_outer
.L4_done:

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
