    .text
    .globl trmm
    .type trmm, @function
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i]*B[k][j])
# Rows are processed in ascending i, so rows k>i are still original when used.
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    leaq (,%rdi,8), %r12        # stride of A rows in bytes
    leaq (,%rsi,8), %rbx        # stride of B rows in bytes
    xorq %r8, %r8               # i
.Li:
    cmpq %rdi, %r8
    jge .Ldone
    xorq %r9, %r9               # j
.Lj:
    cmpq %rsi, %r9
    jge .Lnexti
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10
    leaq (%rcx,%r10,8), %r10    # &B[i][j]
    movsd (%r10), %xmm1         # accumulator
    movq %r8, %r11
    incq %r11
    imulq %rdi, %r11
    addq %r8, %r11
    leaq (%rdx,%r11,8), %r11    # &A[i+1][i]
    leaq (%r10,%rbx), %rax      # &B[i+1][j]
    movq %rdi, %r13
    subq %r8, %r13
    decq %r13                   # count = m-i-1
.Lk:
    testq %r13, %r13
    jz .Lkend
    movsd (%r11), %xmm2
    mulsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    addq %r12, %r11
    addq %rbx, %rax
    decq %r13
    jmp .Lk
.Lkend:
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r10)
    incq %r9
    jmp .Lj
.Lnexti:
    incq %r8
    jmp .Li
.Ldone:
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
