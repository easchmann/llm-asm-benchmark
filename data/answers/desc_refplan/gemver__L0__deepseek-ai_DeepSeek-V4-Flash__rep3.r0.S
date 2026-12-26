.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load pointer arguments from stack
    movq 48(%rsp), %r10   # w
    movq 56(%rsp), %r11   # x
    movq 64(%rsp), %rbx   # y
    movq 72(%rsp), %r12   # z

    # r13 = n & -4  (vector length in elements, multiple of 4)
    movq %rdi, %r13
    andq $-4, %r13

    # ------------------------------------------------------------
    # 1. Update A: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    movq %rdi, %r14          # i = 0
.LA_row_loop:
    testq %r14, %r14
    jge .LA_row_check
    # r14 can't be negative; just proceed
.LA_row_check:
    cmpq %rdi, %r14
    jge .LA_done

    # Broadcast u1[i] and u2[i]
    movq (%rdx,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm4   # u1[i] broadcast
    movq (%r8,%r14,8), %xmm5
    vbroadcastsd %xmm5, %ymm6   # u2[i] broadcast

    # Compute row pointer
    movq %rsi, %rax
    imulq %rdi, %rax
    addq %r14, %rax
    shlq $3, %rax               # A + i*n*8
    addq %rsi, %rax

    # Zero column index
    xorq %r15, %r15             # j = 0

.LA_col_vec:
    cmpq %r13, %r15
    jae .LA_col_tail

    # Load v1[j], v2[j]
    vmovupd (%rcx,%r15,8), %ymm0
    vmovupd (%r9,%r15,8), %ymm1

    # Compute u1[i]*v1[j]
    vmulpd %ymm4, %ymm0, %ymm2
    # Add u2[i]*v2[j]
    vmulpd %ymm6, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    # Load A[i][j..j+3]
    vmovupd (%rax,%r15,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    # Store back
    vmovupd %ymm2, (%rax,%r15,8)

    addq $4, %r15
    jmp .LA_col_vec

.LA_col_tail:
    cmpq %rdi, %r15
    jge .LA_row_next

    # Scalar tail
    movq (%rcx,%r15,8), %xmm0   # v1[j]
    movq (%r9,%r15,8), %xmm1    # v2[j]
    vmulpd %xmm4, %xmm0, %xmm2
    vmulpd %xmm6, %xmm1, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movq (%rax,%r15,8), %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movq %xmm2, (%rax,%r15,8)

    incq %r15
    jmp .LA_col_tail

.LA_row_next:
    incq %r14
    jmp .LA_row_loop
.LA_done:

    # ------------------------------------------------------------
    # 2. x += beta * A^T * y
    # ------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm5   # beta broadcast

    xorq %r14, %r14             # row r
.LB_row_loop:
    cmpq %rdi, %r14
    jge .LB_done

    # Broadcast beta * y[r]
    movq (%rbx,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm4
    vmulpd %ymm5, %ymm4, %ymm4

    # Column pointer to A[r][*]
    movq %rsi, %rax
    imulq %rdi, %rax
    addq %r14, %rax
    shlq $3, %rax
    addq %rsi, %rax

    xorq %r15, %r15             # c = 0
.LB_col_vec:
    cmpq %r13, %r15
    jae .LB_col_tail

    vmovupd (%rax,%r15,8), %ymm0    # A[r][c..c+3]
    vmulpd %ymm4, %ymm0, %ymm1      # beta*y[r]*A[r][c]
    vmovupd (%r11,%r15,8), %ymm2    # x[c..c+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r15,8)

    addq $4, %r15
    jmp .LB_col_vec

.LB_col_tail:
    cmpq %rdi, %r15
    jge .LB_row_next

    movq (%rax,%r15,8), %xmm0
    vmulpd %xmm4, %xmm0, %xmm1
    movq (%r11,%r15,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    movq %xmm1, (%r11,%r15,8)

    incq %r15
    jmp .LB_col_tail

.LB_row_next:
    incq %r14
    jmp .LB_row_loop
.LB_done:

    # ------------------------------------------------------------
    # 3. x += z
    # ------------------------------------------------------------
    xorq %r15, %r15
.LC_vec:
    cmpq %r13, %r15
    jae .LC_tail
    vmovupd (%r12,%r15,8), %ymm0
    vmovupd (%r11,%r15,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r15,8)
    addq $4, %r15
    jmp .LC_vec
.LC_tail:
    cmpq %rdi, %r15
    jge .LC_done
    movq (%r12,%r15,8), %xmm0
    movq (%r11,%r15,8), %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movq %xmm0, (%r11,%r15,8)
    incq %r15
    jmp .LC_tail
.LC_done:

    # ------------------------------------------------------------
    # 4. w += alpha * A * x
    # ------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm7   # alpha broadcast

    xorq %r14, %r14
.LD_row_loop:
    cmpq %rdi, %r14
    jge .LD_done

    # Row pointer to A[i][*]
    movq %rsi, %rax
    imulq %rdi, %rax
    addq %r14, %rax
    shlq $3, %rax
    addq %rsi, %rax

    xorq %r15, %r15
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0 (vector of 4)
.LD_dot_vec:
    cmpq %r13, %r15
    jae .LD_dot_tail
    vmovupd (%rax,%r15,8), %ymm1   # A[i][j..j+3]
    vmovupd (%r11,%r15,8), %ymm2   # x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r15
    jmp .LD_dot_vec
.LD_dot_tail:
    # Reduce 4-lane vector to scalar
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vunpckhpd %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Scalar tail
    cmpq %rdi, %r15
    jge .LD_scalar_done
    vmovsd (%rax,%r15,8), %xmm1
    vmovsd (%r11,%r15,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r15
    jmp .LD_dot_tail
.LD_scalar_done:
    # Now xmm0 contains dot product
    vmovsd %xmm0, %xmm1
    vmulsd %xmm7, %xmm1, %xmm1   # alpha * dot
    movq (%r10,%r14,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    movq %xmm1, (%r10,%r14,8)

    incq %r14
    jmp .LD_row_loop
.LD_done:

    # Restore callee-saved registers
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
