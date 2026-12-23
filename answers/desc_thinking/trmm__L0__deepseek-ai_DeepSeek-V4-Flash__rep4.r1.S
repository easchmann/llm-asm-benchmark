    .text
    .globl trmm
trmm:
    # System V: rdi=m, rsi=n, rdx=alpha (double), rcx=A, r8=B
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha in xmm6 (callee-saved)
    movsd %xmm0, %xmm6

    # Loop i
    xorq %r9, %r9                  # i = 0
.Li_loop:
    cmpq %rdi, %r9
    jge .Ldone

    # B row base = i * n
    movq %rsi, %rax               # rax = n
    imulq %r9, %rax               # rax = i*n
    leaq (%r8,%rax,8), %r10       # r10 = &B[i][0]

    # Loop j
    xorq %r11, %r11               # j = 0
.Lj_loop:
    cmpq %rsi, %r11
    jge .Lnext_i

    # compute B[i][j]
    leaq (%r10,%r11,8), %r14      # &B[i][j]
    movsd (%r14), %xmm1           # B[i][j]

    # Loop k
    leaq 1(%r9), %r15             # k_start = i+1
.Lk_loop:
    cmpq %rdi, %r15
    jge .Lapply_alpha

    # A[k][i] = A[k*m + i]
    movq %r15, %rax
    imulq %rdi, %rax              # k*m
    addq %r9, %rax                # + i
    movsd (%rcx,%rax,8), %xmm2    # A[k][i]

    # B[k][j]
    movq %r15, %rax
    imulq %rsi, %rax              # k*n
    addq %r11, %rax               # + j
    movsd (%r8,%rax,8), %xmm3

    mulsd %xmm2, %xmm3            # A[k][i] * B[k][j]
    addsd %xmm3, %xmm1            # B[i][j] += product

    incq %r15
    jmp .Lk_loop

.Lapply_alpha:
    mulsd %xmm6, %xmm1            # alpha * B[i][j]
    movsd %xmm1, (%r14)           # store result

    incq %r11
    jmp .Lj_loop

.Lnext_i:
    incq %r9
    jmp .Li_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
