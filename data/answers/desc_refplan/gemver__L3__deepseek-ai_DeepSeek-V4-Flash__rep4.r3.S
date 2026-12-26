    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp              # align and save u2, v2 (16 bytes) + 24 padding

    # Save u2 and v2 on stack
    movq    %r8, 0(%rsp)           # u2
    movq    %r9, 8(%rsp)           # v2

    # Load stack arguments (after 6 pushes + subq 40 = rsp_orig - 88)
    movq    96(%rsp), %rbx         # w
    movq    104(%rsp), %rbp        # x
    movq    112(%rsp), %r12        # y
    movq    120(%rsp), %r13        # z

    # Save alpha and beta
    vmovapd %xmm0, %xmm8           # alpha
    vmovapd %xmm1, %xmm9           # beta

    # Register allocation:
    # rdi = n, rsi = A
    # r14 = u1, r15 = v1
    # rbx = w, rbp = x, r12 = y, r13 = z
    # stack[0] = u2, stack[8] = v2
    # rcx = row index, r9 = column index
    # rax = row pointer, r10 = temp

    movq    %rdx, %r14             # u1
    movq    %rcx, %r15             # v1

    # Compute vector limit: n & ~3
    movl    %edi, %r8d
    andl    $-4, %r8d

    # ---------- STEP 1: A = A + u1*v1^T + u2*v2^T ----------
    xorl    %ecx, %ecx             # i = 0
.L1_row:
    cmpq    %rcx, %rdi
    jle     .L1_end

    # Load and broadcast u1[i], u2[i]
    vmovsd  (%r14,%rcx,8), %xmm0   # u1[i]
    movq    0(%rsp), %r10          # u2 pointer
    vmovsd  (%r10,%rcx,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # Compute row_ptr = A + i*n
    movq    %rsi, %rax
    movq    %rcx, %r10
    imulq   %rdi, %r10             # i*n
    addq    %r10, %rax

    # Column loop
    xorl    %r9d, %r9d             # j = 0
.L1_col:
    cmpl    %r8d, %r9d
    jge     .L1_tail

    # Process 4 columns
    vmovupd (%rax,%r9,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r15,%r9,8), %ymm5    # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    movq    8(%rsp), %r10          # v2 pointer
    vmovupd (%r10,%r9,8), %ymm5    # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmovupd %ymm4, (%rax,%r9,8)
    addl    $4, %r9d
    jmp     .L1_col

.L1_tail:
    cmpq    %r9, %rdi
    jle     .L1_next

    vmovsd  (%rax,%r9,8), %xmm4    # A[i][j]
    vmovsd  (%r15,%r9,8), %xmm5    # v1[j]
    vmulsd  %xmm2, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    movq    8(%rsp), %r10          # v2 pointer
    vmovsd  (%r10,%r9,8), %xmm5    # v2[j]
    vmulsd  %xmm3, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    vmovsd  %xmm4, (%rax,%r9,8)
    incq    %r9
    jmp     .L1_tail

.L1_next:
    incq    %rcx
    jmp     .L1_row

.L1_end:

    # ---------- STEP 2: x += beta * A^T y ----------
    xorl    %ecx, %ecx             # r = 0
.L2_row:
    cmpq    %rcx, %rdi
    jle     .L2_end

    # t = beta * y[r]
    vmovsd  (%r12,%rcx,8), %xmm0   # y[r]
    vmulsd  %xmm9, %xmm0, %xmm0    # beta * y[r]
    vbroadcastsd %xmm0, %ymm2

    # row_ptr = A + r*n
    movq    %rsi, %rax
    movq    %rcx, %r10
    imulq   %rdi, %r10             # r*n
    addq    %r10, %rax

    # Column loop
    xorl    %r9d, %r9d             # c = 0
.L2_col:
    cmpl    %r8d, %r9d
    jge     .L2_tail

    # x[c..c+3] += t * A[r][c..c+3]
    vmovupd (%rax,%r9,8), %ymm3    # A[r][c..c+3]
    vmovupd (%rbp,%r9,8), %ymm4    # x[c..c+3]
    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%r9,8)
    addl    $4, %r9d
    jmp     .L2_col

.L2_tail:
    cmpq    %r9, %rdi
    jle     .L2_next

    vmovsd  (%rax,%r9,8), %xmm3    # A[r][c]
    vmovsd  (%rbp,%r9,8), %xmm4    # x[c]
    vmulsd  %xmm2, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%r9,8)
    incq    %r9
    jmp     .L2_tail

.L2_next:
    incq    %rcx
    jmp     .L2_row

.L2_end:

    # ---------- STEP 3: x += z ----------
    xorl    %ecx, %ecx
.L3_loop:
    cmpq    %rcx, %rdi
    jle     .L3_end

    cmpl    %r8d, %ecx
    jge     .L3_tail

    vmovupd (%rbp,%rcx,8), %ymm0
    vmovupd (%r13,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx,8)
    addq    $4, %rcx
    jmp     .L3_loop

.L3_tail:
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rcx,8)
    incq    %rcx
    jmp     .L3_loop

.L3_end:

    # ---------- STEP 4: w += alpha * A * x ----------
    xorl    %ecx, %ecx             # i = 0
.L4_row:
    cmpq    %rcx, %rdi
    jle     .L4_end

    # row_ptr = A + i*n
    movq    %rsi, %rax
    movq    %rcx, %r10
    imulq   %rdi, %r10
    movq    %r10, %r11             # save i*n for w indexing
    addq    %r10, %rax

    # Dot product accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %r9d, %r9d             # j = 0
.L4_col:
    cmpl    %r8d, %r9d
    jge     .L4_tailvec

    vmovupd (%rax,%r9,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rbp,%r9,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r9d
    jmp     .L4_col

.L4_tailvec:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Scalar tail
    cmpq    %r9, %rdi
    jle     .L4_dot_done
.L4_tail:
    vmovsd  (%rax,%r9,8), %xmm1
    vmovsd  (%rbp,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .L4_tail

.L4_dot_done:
    # w[i] += alpha * dot
    vmovsd  (%rbx,%r11,8), %xmm1   # w[i]
    vmulsd  %xmm8, %xmm0, %xmm0    # alpha * dot
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%r11,8)

    incq    %rcx
    jmp     .L4_row

.L4_end:

    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
