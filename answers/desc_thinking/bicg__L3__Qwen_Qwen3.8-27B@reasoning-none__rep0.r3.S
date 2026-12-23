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
    #   [rsp+8] = r (6th argument on stack)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # After the pushes, the 7th argument (r) is at original rsp + 8
    # Since we've pushed 7 registers, rsp has decreased by 7*8 = 56
    # original rsp is at current rsp + 56
    # r is at original rsp + 8 = current rsp + 56 + 8 = current rsp + 64
    movq 64(%rsp), %r11   # r11 = r pointer

    movq %rdi, %r12       # r12 = m
    movq %rsi, %r13       # r13 = n
    movq %rdx, %r14       # r14 = A
    movq %rcx, %r15       # r15 = s
    movq %r8, %rbx        # rbx = q
    movq %r9, %r10        # r10 = p

    # Now compute s = A^T * r: s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # r12 = m, r13 = n, r14 = A, r15 = s, r11 = r

    xorq %rax, %rax       # rax = j = 0

.s_j_loop:
    cmpq %r12, %rax
    jge .s_done

    # For this j, compute s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    xorpd %xmm0, %xmm0    # accumulator = 0.0

    # A[i*m + j] = A + (i*m + j) * 8
    # For i=0: A + j*8
    leaq (%r14, %rax, 8), %rcx   # rcx = &A[0*m + j] = A + j*8

    xorq %rdi, %rdi       # rdi = i = 0

.s_i_loop:
    cmpq %r13, %rdi
    jge .s_i_done

    # Load A[i*m + j] from rcx
    movsd (%rcx), %xmm1
    # Load r[i]
    movsd (%r11, %rdi, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

    # Advance rcx by m*8
    leaq (%rcx, %r12, 8), %rcx

    incq %rdi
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
    # r12 = m, r13 = n, r14 = A, rbx = q, r10 = p

    xorq %rax, %rax       # rax = i = 0

.q_i_loop:
    cmpq %r13, %rax
    jge .q_done

    # For this i, compute q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    xorpd %xmm0, %xmm0    # accumulator = 0.0

    # Row i starts at A + i*m*8
    movq %rax, %rcx
    imulq %r12, %rcx      # rcx = i * m
    leaq (%r14, %rcx, 8), %rdi   # rdi = &A[i*m + 0] = start of row i

    xorq %rcx, %rcx       # rcx = j = 0

.q_j_loop:
    cmpq %r12, %rcx
    jge .q_j_done

    # Load A[i*m + j]
    movsd (%rdi, %rcx, 8), %xmm1
    # Load p[j]
    movsd (%r10, %rcx, 8), %xmm2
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
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
