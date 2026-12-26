    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z

    # Keep alpha in xmm0, beta in xmm1
    # r15 = n & ~3 (number of 4-element vector iterations)
    movq %rdi, %r15
    andq $-4, %r15

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq %r14, %r14        # i = 0
.L1_row_loop:
    cmpq %rdi, %r14
    jge .L1_done

    # Broadcast u1[i], u2[i] into ymm4, ymm6
    vbroadcastsd (%rdx,%r14,8), %ymm4   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm6    # u2[i]

    # r13 = A + i*n
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %rsi, %r13

    # Process columns in chunks of 4
    xorq %rax, %rax        # j = 0
.L1_col_vec:
    cmpq %r15, %rax
    jge .L1_col_tail

    vmovupd (%rcx,%rax,8), %ymm2       # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm3        # v2[j..j+3]
    vmulpd %ymm4, %ymm2, %ymm5         # u1[i]*v1[j]
    vmulpd %ymm6, %ymm3, %ymm7         # u2[i]*v2[j]
    vaddpd %ymm5, %ymm7, %ymm7         # sum

    vmovupd (%r13,%rax,8), %ymm2       # A[i][j..j+3]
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
    xorq %r14, %r14        # i = 0 (column index)
.L2_col_loop:
    cmpq %rdi, %r14
    jge .L2_done

    # Accumulate sum over j
    vxorpd %xmm2, %xmm2, %xmm2   # acc = 0.0
    xorq %rax, %rax              # j = 0
.L2_scalar:
    cmpq %rdi, %rax
    jge .L2_done_col

    # Load A[j][i] = A[j*n + i]
    movq %rsi, %r13
    imulq %rdi, %r13        # j*n
    addq %rsi, %r13
    addq %r14, %r13         # + i
    # Now r13 points to A[j][i]
    # But we need A[j*n + i], so the address is A + j*n + i
    # Since r13 = A + j*n + i, use (%r13)
    movsd (%r13), %xmm3     # A[j][i]
    movsd (%rbx,%rax,8), %xmm4    # y[j]
    mulsd %xmm1, %xmm4            # beta*y[j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2            # acc += beta*y[j]*A[j][i]

    incq %rax
    jmp .L2_scalar

.L2_done_col:
    # x[i] += acc
    movsd (%r11,%r14,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%r14,8)

    incq %r14
    jmp .L2_col_loop

.L2_done:

    # ------------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ------------------------------------------------------------
    # Vector part
    xorq %rax, %rax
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
    xorq %r14, %r14        # i = 0
.L4_row_loop:
    cmpq %rdi, %r14
    jge .L4_done

    # r13 = A + i*n
    movq %rsi, %r13
    imulq %rdi, %r13
    addq %rsi, %r13

    vxorpd %ymm2, %ymm2, %ymm2   # acc = 0
    xorq %rax, %rax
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
    # Reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Scalar tail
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
