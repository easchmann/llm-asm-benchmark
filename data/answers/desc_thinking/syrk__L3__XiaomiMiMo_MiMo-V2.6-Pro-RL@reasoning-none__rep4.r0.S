.section .text
.globl syrk
syrk:
    # System V ABI: integer args in rdi, rsi, rdx; float args in xmm0, xmm1, xmm2
    # but the C prototype is: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # so: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    pushq %rbp
    movq %rsp, %rbp

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A

    # Handle n == 0 (though problem says n >= 1)
    testq %rdi, %rdi
    jz .syrk_end

    # Preserve base pointers
    movq %rdx, %r12          # r12 = C base
    movq %rcx, %r13          # r13 = A base

    # For each row i in 0..n-1
    xorq %r14, %r14          # r14 = i (row index)

.syrk_row_loop:
    cmpq %rdi, %r14
    jge .syrk_end

    # Compute pointer to C[i] row: r12 + i*n*8
    # Compute pointer to A[i] row: r13 + i*m*8
    movq %r14, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    addq %r12, %rax           # rax = &C[i][0]
    movq %rax, %r15           # r15 = &C[i][0]

    movq %r14, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %r13, %rax           # rax = &A[i][0]

    # For each column j in 0..i (lower triangle)
    xorq %rbx, %rbx           # rbx = j

.syrk_col_loop:
    cmpq %r14, %rbx
    jg .syrk_end_col_loop

    # Compute A[i] * A[j]^T = sum_k A[i][k] * A[j][k] for k = 0..m-1
    # Load A[i] row pointer and A[j] row pointer
    movq %rax, %r8            # r8 = &A[i][0] (current)
    movq %rbx, %r9
    imulq %rsi, %r9
    shlq $3, %r9
    addq %r13, %r9            # r9 = &A[j][0]

    # Result: C[i][j] = alpha * sum + beta * C[i][j]
    # Compute sum first using scalar SSE2
    xorpd %xmm2, %xmm2        # sum accumulator
    movq %rsi, %r10           # r10 = m counter
    xorq %r11, %r11           # k = 0

.syrk_inner_loop:
    cmpq %rsi, %r11
    jge .syrk_inner_done

    movsd (%r8), %xmm3
    mulsd (%r9), %xmm3
    addsd %xmm3, %xmm2

    addq $8, %r8
    addq $8, %r9
    addq $1, %r11
    jmp .syrk_inner_loop

.syrk_inner_done:
    # xmm2 = sum
    mulsd %xmm0, %xmm2        # alpha * sum

    # Load C[i][j]
    movq %r15, %rcx
    movq %rbx, %rdx
    shlq $3, %rdx
    addq %rdx, %rcx           # rcx = &C[i][j]
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3        # beta * C[i][j]
    addsd %xmm2, %xmm3        # alpha*sum + beta*C[i][j]
    movsd %xmm3, (%rcx)

    addq $1, %rbx
    jmp .syrk_col_loop

.syrk_end_col_loop:
    addq $1, %r14
    jmp .syrk_row_loop

.syrk_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
