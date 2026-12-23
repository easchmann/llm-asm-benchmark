.globl gemver
gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # save alpha and beta
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9

    # load stack parameters (after 6 pushes: rsp = entry - 48)
    movq 56(%rsp), %r10   # w
    movq 64(%rsp), %r11   # x
    movq 72(%rsp), %r12   # y
    movq 80(%rsp), %rbx   # z

    # r14 = n & -4 (vector count)
    movq %rdi, %r14
    andq $-4, %r14

    # r15 = 8*n (row stride in bytes)
    movq %rdi, %r15
    shlq $3, %r15

    # ---- Step 1: A = A + u1*v1^T + u2*v2^T ----
    xorq %r13, %r13              # row index
    movq %rsi, %rax              # A pointer

.Lrow_loop_1:
    cmpq %rdi, %r13
    jge .Lend_loop_1

    # broadcast u1[r13]
    vmovsd (%rdx,%r13,8), %xmm6
    vpermilpd $0, %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6

    # broadcast u2[r13]
    vmovsd (%r8,%r13,8), %xmm7
    vpermilpd $0, %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    xorl %ebp, %ebp              # column index

.Lcol_loop_1:
    cmpq %r14, %rbp
    jge .Ltail_1

    vmovupd (%rax,%rbp,8), %ymm2      # A[i][j:j+3]
    vmovupd (%rcx,%rbp,8), %ymm3      # v1[j:j+3]
    vmovupd (%r9,%rbp,8), %ymm4       # v2[j:j+3]

    vmulpd %ymm6, %ymm3, %ymm5
    vaddpd %ymm2, %ymm5, %ymm2
    vmulpd %ymm7, %ymm4, %ymm5
    vaddpd %ymm2, %ymm5, %ymm2

    vmovupd %ymm2, (%rax,%rbp,8)
    addq $4, %rbp
    jmp .Lcol_loop_1

.Ltail_1:
    cmpq %rdi, %rbp
    jge .Lnext_row_1

    # reload u1,r13 and u2,r13 for scalar tail
    vmovsd (%rdx,%r13,8), %xmm0
    vmovsd (%r8,%r13,8), %xmm1

.Ltail_col_1:
    vmovsd (%rax,%rbp,8), %xmm2
    vmovsd (%rcx,%rbp,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm5
    vaddsd %xmm2, %xmm5, %xmm2
    vmovsd (%r9,%rbp,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm5
    vaddsd %xmm2, %xmm5, %xmm2
    vmovsd %xmm2, (%rax,%rbp,8)
    incq %rbp
    cmpq %rdi, %rbp
    jl .Ltail_col_1

.Lnext_row_1:
    addq %r15, %rax              # advance row
    incq %r13
    jmp .Lrow_loop_1
.Lend_loop_1:

    # ---- Step 2: x = x + beta * A^T * y ----
    xorq %r13, %r13
    movq %rsi, %rax

.Lrow_loop_2:
    cmpq %rdi, %r13
    jge .Lend_loop_2

    # t = beta * y[r13]
    vmovsd (%r12,%r13,8), %xmm2
    vmulsd %xmm9, %xmm2, %xmm2
    vpermilpd $0, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    xorl %ebp, %ebp

.Lcol_loop_2:
    cmpq %r14, %rbp
    jge .Ltail_2

    vmovupd (%rax,%rbp,8), %ymm3      # A[r13][j:j+3]
    vmovupd (%r11,%rbp,8), %ymm4      # x[j:j+3]
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%r11,%rbp,8)
    addq $4, %rbp
    jmp .Lcol_loop_2

.Ltail_2:
    cmpq %rdi, %rbp
    jge .Lnext_row_2

.Ltail_col_2:
    vmovsd (%rax,%rbp,8), %xmm3
    vmovsd (%r11,%rbp,8), %xmm4
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm4, %xmm5, %xmm4
    vmovsd %xmm4, (%r11,%rbp,8)
    incq %rbp
    cmpq %rdi, %rbp
    jl .Ltail_col_2

.Lnext_row_2:
    addq %r15, %rax
    incq %r13
    jmp .Lrow_loop_2
.Lend_loop_2:

    # ---- Step 3: x = x + z ----
    xorl %ebp, %ebp

.Lloop_3:
    cmpq %r14, %rbp
    jge .Ltail_3

    vmovupd (%r11,%rbp,8), %ymm0
    vmovupd (%rbx,%rbp,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r11,%rbp,8)
    addq $4, %rbp
    jmp .Lloop_3

.Ltail_3:
    cmpq %rdi, %rbp
    jge .Lend_3

.Ltail_col_3:
    vmovsd (%r11,%rbp,8), %xmm0
    vmovsd (%rbx,%rbp,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r11,%rbp,8)
    incq %rbp
    cmpq %rdi, %rbp
    jl .Ltail_col_3

.Lend_3:

    # ---- Step 4: w = w + alpha * A * x ----
    xorq %r13, %r13
    movq %rsi, %rax

.Lrow_loop_4:
    cmpq %rdi, %r13
    jge .Lend_4

    vxorpd %ymm0, %ymm0, %ymm0    # dot accumulator
    xorl %ebp, %ebp

.Lcol_loop_4:
    cmpq %r14, %rbp
    jge .Lreduce_4

    vmovupd (%rax,%rbp,8), %ymm2      # A[row][j:j+3]
    vmovupd (%r11,%rbp,8), %ymm3      # x[j:j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0
    addq $4, %rbp
    jmp .Lcol_loop_4

.Lreduce_4:
    # reduce 4 lanes in ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0

    cmpq %rdi, %rbp
    jge .Lupdate_w_4

.Ltail_4:
    vmovsd (%rax,%rbp,8), %xmm2
    vmovsd (%r11,%rbp,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
    incq %rbp
    cmpq %rdi, %rbp
    jl .Ltail_4

.Lupdate_w_4:
    vmulsd %xmm8, %xmm0, %xmm0    # alpha * dot
    vmovsd (%r10,%r13,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%r13,8)

.Lnext_row_4:
    addq %r15, %rax
    incq %r13
    jmp .Lrow_loop_4
.Lend_4:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
