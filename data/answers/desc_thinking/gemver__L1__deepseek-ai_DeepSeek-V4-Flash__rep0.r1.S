    .text
    .globl gemver
    .type gemver,@function
gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    movq  %rdi, %r15      # n
    movq  %rsi, %rbx      # A
    movq  %rdx, %r12      # u1
    movq  %rcx, %r13      # v1
    movq  %r8,  %r14      # u2
    movq  %r9,  %rsi      # v2
    movsd %xmm0, -8(%rbp) # alpha
    movsd %xmm1, -16(%rbp)# beta

    # Stack layout after prologue:
    # rbp-8: alpha, rbp-16: beta
    # Stack arguments start at 16(%rbp) because:
    #   - 8 bytes return address
    #   - 8 bytes saved rbp
    # But we also pushed 5 registers (rbx, r12-r15), so:
    #   rbp+16 = first stack arg (w pointer)
    #   rbp+24 = x pointer
    #   rbp+32 = y pointer
    #   rbp+40 = z pointer
    movq  16(%rbp), %rax  # w
    movq  24(%rbp), %rcx  # x
    movq  32(%rbp), %rdx  # y
    movq  40(%rbp), %r8   # z

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq  %rdi, %rdi
.L1:
    cmpq  %r15, %rdi
    jge   .L1done
    movq  %rdi, %r9
    imulq %r15, %r9       # row offset i*n
    movsd (%r12,%rdi,8), %xmm0   # u1[i]
    movsd (%r14,%rdi,8), %xmm1   # u2[i]
    xorq  %r10, %r10
.L2:
    cmpq  %r15, %r10
    jge   .L2done
    leaq  (%rbx,%r9,8), %r11
    movsd (%r11,%r10,8), %xmm2   # A[i][j]
    movsd (%r13,%r10,8), %xmm3   # v1[j]
    movsd (%rsi,%r10,8), %xmm4   # v2[j]
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm4
    addsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r11,%r10,8)
    incq  %r10
    jmp   .L2
.L2done:
    incq  %rdi
    jmp   .L1
.L1done:

    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    movsd -16(%rbp), %xmm0       # beta
    xorq  %rdi, %rdi
.L3:
    cmpq  %r15, %rdi
    jge   .L3done
    xorpd %xmm1, %xmm1           # sum
    xorq  %r10, %r10
.L4:
    cmpq  %r15, %r10
    jge   .L4done
    movq  %r10, %rax
    imulq %r15, %rax
    addq  %rdi, %rax
    leaq  (%rbx,%rax,8), %r11
    movsd (%r11), %xmm2          # A[j][i]
    movsd (%rdx,%r10,8), %xmm3   # y[j]
    mulsd %xmm2, %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, %xmm1
    incq  %r10
    jmp   .L4
.L4done:
    movsd (%rcx,%rdi,8), %xmm2   # x[i]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%rdi,8)
    incq  %rdi
    jmp   .L3
.L3done:

    # Step 3: x[i] += z[i]
    xorq  %rdi, %rdi
.L5:
    cmpq  %r15, %rdi
    jge   .L5done
    movsd (%rcx,%rdi,8), %xmm0
    movsd (%r8,%rdi,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rdi,8)
    incq  %rdi
    jmp   .L5
.L5done:

    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movsd -8(%rbp), %xmm0        # alpha
    xorq  %rdi, %rdi
.L6:
    cmpq  %r15, %rdi
    jge   .L6done
    movq  %rdi, %r9
    imulq %r15, %r9
    leaq  (%rbx,%r9,8), %r11    # row i
    xorpd %xmm1, %xmm1          # sum
    xorq  %r10, %r10
.L7:
    cmpq  %r15, %r10
    jge   .L7done
    movsd (%r11,%r10,8), %xmm2  # A[i][j]
    movsd (%rcx,%r10,8), %xmm3  # x[j]
    mulsd %xmm2, %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, %xmm1
    incq  %r10
    jmp   .L7
.L7done:
    movsd (%rax,%rdi,8), %xmm2  # w[i]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax,%rdi,8)
    incq  %rdi
    jmp   .L6
.L6done:

    vzeroupper
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size gemver,.-gemver
