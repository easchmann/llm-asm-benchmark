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
    #   -48(%rbp) = i
    #   -56(%rbp) = j
    #   -64(%rbp) = k

    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movsd %xmm0, -24(%rbp)
    movq %rdx, -32(%rbp)
    movq %rcx, -40(%rbp)
    movq $0, -48(%rbp)     # i = 0

.Li:
    movq -48(%rbp), %r15
    movq -8(%rbp), %rax
    cmpq %rax, %r15
    jge .Lend

    movq $0, -56(%rbp)     # j = 0

.Lj:
    movq -56(%rbp), %r15
    movq -16(%rbp), %rax
    cmpq %rax, %r15
    jge .Lnext_i

    # i = -48(%rbp), j = -56(%rbp)
    # k from i+1 to m-1
    movq -48(%rbp), %r15
    addq $1, %r15
    movq %r15, -64(%rbp)   # k = i + 1

.Lk:
    movq -64(%rbp), %r15   # k
    movq -8(%rbp), %rax
    cmpq %rax, %r15
    jge .Lafter_k

    # Accumulate: B[i*n+j] += A[k*m+i] * B[k*n+j]
    movq -48(%rbp), %r13    # i
    movq -56(%rbp), %r12    # j
    movq -64(%rbp), %r14    # k
    movq -8(%rbp), %rbx     # m
    movq -16(%rbp), %rax    # n
    movq -32(%rbp), %r11    # A
    movq -40(%rbp), %r10    # B

    # A[k*m + i]
    imulq %rbx, %r14        # r14 = k * m
    addq %r13, %r14         # r14 = k*m + i
    shlq $3, %r14           # r14 = (k*m+i)*8
    addq %r11, %r14         # r14 = &A[k*m+i]
    movsd (%r14), %xmm0     # xmm0 = A[k*m+i]

    # B[k*n + j]
    imulq %rax, %r14        # r14 = k * n
    addq %r12, %r14         # r14 = k*n + j
    shlq $3, %r14           # r14 = (k*n+j)*8
    addq %r10, %r14         # r14 = &B[k*n+j]
    movsd (%r14), %xmm1     # xmm1 = B[k*n+j]
    mulsd %xmm0, %xmm1      # xmm1 = A[k*m+i] * B[k*n+j]

    # B[i*n + j] += xmm1
    imulq %rax, %r13        # r13 = i * n
    addq %r12, %r13         # r13 = i*n + j
    shlq $3, %r13           # r13 = (i*n+j)*8
    addq %r10, %r13         # r13 = &B[i*n+j]
    movsd (%r13), %xmm2     # xmm2 = B[i*n+j]
    addsd %xmm1, %xmm2      # xmm2 += A[k*m+i]*B[k*n+j]
    movsd %xmm2, (%r13)     # B[i*n+j] = xmm2

    # k++
    addq $1, -64(%rbp)
    jmp .Lk

.Lafter_k:
    # B[i*n+j] *= alpha
    movq -48(%rbp), %r13    # i
    movq -56(%rbp), %r12    # j
    movq -16(%rbp), %rax    # n
    movq -40(%rbp), %r10    # B

    imulq %rax, %r13        # r13 = i * n
    addq %r12, %r13         # r13 = i*n + j
    shlq $3, %r13           # r13 = (i*n+j)*8
    addq %r10, %r13         # r13 = &B[i*n+j]
    
    movsd -24(%rbp), %xmm0  # xmm0 = alpha
    movsd (%r13), %xmm1     # xmm1 = B[i*n+j]
    mulsd %xmm0, %xmm1      # xmm1 = alpha * B[i*n+j]
    movsd %xmm1, (%r13)     # B[i*n+j] = alpha * B[i*n+j]

    # j++
    addq $1, -56(%rbp)
    jmp .Lj

.Lnext_i:
    addq $1, -48(%rbp)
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
