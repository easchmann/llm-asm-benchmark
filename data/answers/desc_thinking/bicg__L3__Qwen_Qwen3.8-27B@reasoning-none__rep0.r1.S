    .text
    .globl bicg
    .type bicg, @function

bicg:
    # void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    # System V ABI:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   [rsp+8] = r

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12  # r12 = m
    movq %rsi, %r13  # r13 = n
    movq %rdx, %r14  # r14 = A
    movq %rcx, %r15  # r15 = s
    movq %r8, %rbx   # rbx = q
    movq %r9, %r11   # r11 = p

    # Load r pointer from stack
    movq 8(%rsp), %r10  # r10 = r

    # Compute s = A^T * r: s[j] = sum over i of A[i*m + j] * r[i], for j in 0..m-1
    # Compute q = A * p: q[i] = sum over j of A[i*m + j] * p[j], for i in 0..n-1

    # First compute s = A^T * r
    # For each j in 0..m-1:
    #   s[j] = 0
    #   For each i in 0..n-1:
    #     s[j] += A[i*m + j] * r[i]

    # r12 = m, r13 = n, r14 = A, r15 = s, r10 = r
    # Loop variable: rax for j, rcx for i

    xorq %rax, %rax  # rax = j = 0

.s_j_loop:
    cmpq %r12, %rax
    jge .s_done

    # For this j, compute s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    xorpd %xmm0, %xmm0  # accumulator = 0.0

    # A[i*m + j] = A + (i*m + j) * 8 = A + j*8 + i*m*8
    # Base address for i=0: A + j*8
    leaq (%r14, %rax, 8), %rdi  # rdi = &A[0*m + j] = A + j*8

    xorq %rcx, %rcx  # rcx = i = 0

.s_i_loop:
    cmpq %r13, %rcx
    jge .s_i_done

    # Load A[i*m + j]
    movsd (%rdi), %xmm1
    # Load r[i]
    movsd (%r10, %rcx, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

    # Advance rdi by m*8
    leaq (%rdi, %r12, 8), %rdi

    incq %rcx
    jmp .s_i_loop

.s_i_done:
    # Store s[j]
    movsd %xmm0, (%r15, %rax, 8)

    incq %rax
    jmp .s_j_loop

.s_done:

    # Now compute q = A * p
    # For each i in 0..n-1:
    #   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]

    # r12 = m, r13 = n, r14 = A, rbx = q, r11 = p

    xorq %rax, %rax  # rax = i = 0

.q_i_loop:
    cmpq %r13, %rax
    jge .q_done

    # For this i, compute q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    xorpd %xmm0, %xmm0  # accumulator = 0.0

    # Row i starts at A + i*m*8
    # Compute i*m
    movq %rax, %rcx
    imulq %r12, %rcx
    leaq (%r14, %rcx, 8), %rdi  # rdi = &A[i*m + 0] = start of row i

    xorq %rcx, %rcx  # rcx = j = 0

.q_j_loop:
    cmpq %r12, %rcx
    jge .q_j_done

    # Load A[i*m + j]
    movsd (%rdi, %rcx, 8), %xmm1
    # Load p[j]
    movsd (%r11, %rcx, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .q_j_loop

.q_j_done:
    # Store q[i]
    movsd %xmm0, (%rbx, %rax, 8)

    incq %rax
    jmp .q_i_loop

.q_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
