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

    # Save n in r13, vector_len in r14
    movq %rdi, %r13
    movq %rdi, %r14
    andq $-4, %r14

    # ------------------------------------------------------------
    # 1. Update A: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq %r15, %r15          # i = 0
.LA_row_loop:
    cmpq %r13, %r15
    jge .LA_done

    # Broadcast u1[i] and u2[i]
    movq (%rdx,%r15,8), %xmm3
    vbroadcastsd %xmm3, %ymm4   # u1[i]
    movq (%r8,%r15,8), %xmm5
    vbroadcastsd %xmm5, %ymm6   # u2[i]

    # Row pointer: A + i*n*8
    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%rsi,%rax,8), %rax

    xorq %rdi, %rdi            # j = 0
.LA_col_vec:
    cmpq %r14, %rdi
    jae .LA_col_tail

    # Load v1[j], v2[j]
    vmovupd (%rcx,%rdi,8), %ymm0
    vmovupd (%r9,%rdi,8), %ymm1

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd %ymm4, %ymm0, %ymm2
    vmulpd %ymm6, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    # Load A[i][j..j+3] and add
    vmovupd (%rax,%rdi,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    # Store back
    vmovupd %ymm2, (%rax,%rdi,8)

    addq $4, %rdi
    jmp .LA_col_vec

.LA_col_tail:
    cmpq %r13, %rdi
    jge .LA_row_next

    # Scalar tail
    movq (%rcx,%rdi,8), %xmm0   # v1[j]
    movq (%r9,%rdi,8), %xmm1    # v2[j]
    vmulpd %xmm4, %xmm0, %xmm2
    vmulpd %xmm6, %xmm1, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movq (%rax,%rdi,8), %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movq %xmm2, (%rax,%rdi,8)

    incq %rdi
    jmp .LA_col_tail

.LA_row_next:
    incq %r15
    jmp .LA_row_loop
.LA_done:

    # ------------------------------------------------------------
    # 2. x += beta * A^T * y
    # ------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm5   # beta broadcast

    xorq %r15, %r15             # row r
.LB_row_loop:
    cmpq %r13, %r15
    jge .LB_done

    # Broadcast beta * y[r]
    movq (%rbx,%r15,8), %xmm3
    vbroadcastsd %xmm3, %ymm4
    vmulpd %ymm5, %ymm4, %ymm4

    # Row pointer: A + r*n*8
    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%rsi,%rax,8), %rax

    xorq %rdi, %rdi             # c = 0
.LB_col_vec:
    cmpq %r14, %rdi
    jae .LB_col_tail

    vmovupd (%rax,%rdi,8), %ymm0    # A[r][c..c+3]
    vmulpd %ymm4, %ymm0, %ymm1      # beta*y[r]*A[r][c]
    vmovupd (%r11,%rdi,8), %ymm2    # x[c..c+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)

    addq $4, %rdi
    jmp .LB_col_vec

.LB_col_tail:
    cmpq %r13, %rdi
    jge .LB_row_next

    movq (%rax,%rdi,8), %xmm0
    vmulpd %xmm4, %xmm0, %xmm1
    movq (%r11,%rdi,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    movq %xmm1, (%r11,%rdi,8)

    incq %rdi
    jmp .LB_col_tail

.LB_row_next:
    incq %r15
    jmp .LB_row_loop
.LB_done:

    # ------------------------------------------------------------
    # 3. x += z
    # ------------------------------------------------------------
    xorq %rdi, %rdi
.LC_vec:
    cmpq %r14, %rdi
    jae .LC_tail
    vmovupd (%r12,%rdi,8), %ymm0
    vmovupd (%r11,%rdi,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdi,8)
    addq $4, %rdi
    jmp .LC_vec
.LC_tail:
    cmpq %r13, %rdi
    jge .LC_done
    movq (%r12,%rdi,8), %xmm0
    movq (%r11,%rdi,8), %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movq %xmm0, (%r11,%rdi,8)
    incq %rdi
    jmp .LC_tail
.LC_done:

    # ------------------------------------------------------------
    # 4. w += alpha * A * x
    # ------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm7   # alpha broadcast

    xorq %r15, %r15
.LD_row_loop:
    cmpq %r13, %r15
    jge .LD_done

    # Row pointer: A + i*n*8
    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%rsi,%rax,8), %rax

    xorq %rdi, %rdi
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0 (vector of 4)
.LD_dot_vec:
    cmpq %r14, %rdi
    jae .LD_dot_tail
    vmovupd (%rax,%rdi,8), %ymm1   # A[i][j..j+3]
    vmovupd (%r11,%rdi,8), %ymm2   # x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdi
    jmp .LD_dot_vec
.LD_dot_tail:
    # Reduce 4-lane vector to scalar
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vunpckhpd %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Scalar tail
    cmpq %r13, %rdi
    jge .LD_scalar_done
    vmovsd (%rax,%rdi,8), %xmm1
    vmovsd (%r11,%rdi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdi
    jmp .LD_dot_tail
.LD_scalar_done:
    # Now xmm0 contains dot product
    vmovsd %xmm0, %xmm1, %xmm1   # copy dot product to xmm1
    vmulsd %xmm7, %xmm1, %xmm1   # alpha * dot
    movq (%r10,%r15,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    movq %xmm1, (%r10,%r15,8)

    incq %r15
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
