    .globl trmm
    .type trmm, @function
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # System V: %rdi=m, %rsi=n, %xmm0=alpha, %rdx=A, %rcx=B

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters to stack for safe access
    # Layout (rbp-relative):
    #   -8(%rbp)  = m
    #   -16(%rbp) = n
    #   -24(%rbp) = alpha (8 bytes)
    #   -32(%rbp) = A
    #   -40(%rbp) = B

    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movsd %xmm0, -24(%rbp)
    movq %rdx, -32(%rbp)
    movq %rcx, -40(%rbp)

    movq $0, %r12              # i = 0

.Li:
    movq -8(%rbp), %rax
    cmpq %rax, %r12
    jge .Lend

    movq $0, %r13              # j = 0

.Lj:
    movq -16(%rbp), %rax
    cmpq %rax, %r13
    jge .Lnext_i

    # i = %r12, j = %r13
    # k from i+1 to m-1
    movq %r12, %r14
    addq $1, %r14              # r14 = k = i + 1

    # Load B[i*n+j] into xmm0 as accumulator
    movq -16(%rbp), %rax       # rax = n
    movq %r12, %r15            # r15 = i
    imulq %rax, %r15           # r15 = i * n
    addq %r13, %r15            # r15 = i*n + j
    shlq $3, %r15              # r15 = (i*n+j)*8
    movq -40(%rbp), %rax       # rax = B
    addq %rax, %r15            # r15 = &B[i*n+j]
    movsd (%r15), %xmm0        # xmm0 = B[i*n+j]

.Lk:
    movq -8(%rbp), %rax
    cmpq %rax, %r14
    jge .Lafter_k

    # Accumulate: B[i*n+j] += A[k*m+i] * B[k*n+j]
    movq -32(%rbp), %rax       # rax = A
    movq -8(%rbp), %rbx        # rbx = m
    movq %r14, %r11            # r11 = k
    imulq %rbx, %r11           # r11 = k * m
    addq %r12, %r11            # r11 = k*m + i
    shlq $3, %r11              # r11 = (k*m+i)*8
    addq %rax, %r11            # r11 = &A[k*m+i]
    movsd (%r11), %xmm1        # xmm1 = A[k*m+i]

    movq -40(%rbp), %rax       # rax = B
    movq -16(%rbp), %rbx       # rbx = n
    movq %r14, %r11            # r11 = k
    imulq %rbx, %r11           # r11 = k * n
    addq %r13, %r11            # r11 = k*n + j
    shlq $3, %r11              # r11 = (k*n+j)*8
    addq %rax, %r11            # r11 = &B[k*n+j]
    movsd (%r11), %xmm2        # xmm2 = B[k*n+j]
    mulsd %xmm1, %xmm2         # xmm2 = A[k*m+i] * B[k*n+j]
    addsd %xmm2, %xmm0         # xmm0 += A[k*m+i]*B[k*n+j]

    # k++
    addq $1, %r14
    jmp .Lk

.Lafter_k:
    # B[i*n+j] *= alpha
    movsd -24(%rbp), %xmm1     # xmm1 = alpha
    mulsd %xmm1, %xmm0         # xmm0 = alpha * B[i*n+j]
    movsd %xmm0, (%r15)        # B[i*n+j] = xmm0

    # j++
    addq $1, %r13
    jmp .Lj

.Lnext_i:
    addq $1, %r12
    jmp .Li

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size trmm, .-trmm
