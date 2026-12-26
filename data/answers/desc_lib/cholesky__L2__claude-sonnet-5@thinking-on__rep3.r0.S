.globl cholesky
.type cholesky, @function
cholesky:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rbx        # rbx = n
    movq %rsi, %rbp        # rbp = A

    xorq %r12, %r12        # i = 0
.Louter_loop:
    cmpq %rbx, %r12
    jge .Ldone

    xorq %r13, %r13        # j = 0
.Linner_loop:
    cmpq %r12, %r13
    jg .Linner_done        # loop while j <= i

    # r15 = &A[i*n+j]
    movq %r12, %rax
    imulq %rbx, %rax
    addq %r13, %rax
    leaq (%rbp, %rax, 8), %r15
    movsd (%r15), %xmm0    # sum = A[i*n+j]

    xorq %r14, %r14        # k = 0
.Lk_loop:
    cmpq %r13, %r14
    jge .Lk_done           # loop while k < j

    # xmm1 = A[i*n+k]
    movq %r12, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    leaq (%rbp, %rax, 8), %rdx
    movsd (%rdx), %xmm1

    # xmm2 = A[j*n+k]
    movq %r13, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    leaq (%rbp, %rax, 8), %rdx
    movsd (%rdx), %xmm2

    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0

    incq %r14
    jmp .Lk_loop

.Lk_done:
    cmpq %r13, %r12
    je .Ldiag

    # off-diagonal: result = sum / A[j*n+j]
    movq %r13, %rax
    imulq %rbx, %rax
    addq %r13, %rax
    leaq (%rbp, %rax, 8), %rdx
    movsd (%rdx), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r15)
    jmp .Linner_next

.Ldiag:
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0    # compare sum to 0
    jbe .Lfail             # not positive definite

    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r15)

.Linner_next:
    incq %r13
    jmp .Linner_loop

.Linner_done:
    incq %r12
    jmp .Louter_loop

.Ldone:
    xorq %rax, %rax
    jmp .Lret

.Lfail:
    leaq 1(%r12), %rax

.Lret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
