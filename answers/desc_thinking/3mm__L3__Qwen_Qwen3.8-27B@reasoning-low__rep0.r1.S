    .text
    .globl mm3

mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $48, %rsp

    # Save sizes and E pointer to local stack
    movq %rdi, (%rsp)        # ni
    movq %rsi, 8(%rsp)       # nj
    movq %rdx, 16(%rsp)      # nk
    movq %rcx, 24(%rsp)      # nl
    movq %r8,  32(%rsp)      # nm
    movq %r9,  40(%rsp)      # E

    # Load matrix pointers from original stack args
    movq 104(%rsp), %rbx     # A
    movq 112(%rsp), %r12     # B
    movq 120(%rsp), %r13     # F
    movq 128(%rsp), %r14     # C
    movq 136(%rsp), %r15     # D
    movq 144(%rsp), %rbp     # G

    # E = A * B : matmul(ni, nj, nk, A, B, E)
    movq (%rsp),  %rdi
    movq 8(%rsp),  %rsi
    movq 16(%rsp), %rdx
    movq %rbx, %rcx
    movq %r12, %r8
    movq 40(%rsp), %r9
    call L_matmul

    # F = C * D : matmul(nj, nl, nm, C, D, F)
    movq 8(%rsp),  %rdi
    movq 24(%rsp), %rsi
    movq 32(%rsp), %rdx
    movq %r14, %rcx
    movq %r15, %r8
    movq %r13, %r9
    call L_matmul

    # G = E * F : matmul(ni, nl, nj, E, F, G)
    movq (%rsp),  %rdi
    movq 24(%rsp), %rsi
    movq 8(%rsp),  %rdx
    movq 40(%rsp), %rcx
    movq %r13, %r8
    movq %rbp, %r9
    call L_matmul

    addq $48, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# L_matmul: C = A * B
#   %rdi = m (rows of A / rows of C)
#   %rsi = n (cols of B / cols of C)
#   %rdx = k (inner dimension)
#   %rcx = A (m x k, row-major)
#   %r8  = B (k x n, row-major)
#   %r9  = C (m x n, row-major)
L_matmul:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorq %r12, %r12          # i = 0
L_i_loop:
    cmpq %r12, %rdi          # i < m?
    jge L_i_done

    # r13 = &A[i][0] = A + i*k*8
    imulq %rdx, %r12         # r12 = i * k
    leaq (%rcx, %r12, 8), %r13

    # r14 = &C[i][0] = C + i*n*8
    imulq %rsi, %r12         # r12 = i * n
    leaq (%r9, %r12, 8), %r14

    xorq %r15, %r15          # j = 0
L_j_loop:
    cmpq %r15, %rsi          # j < n?
    jge L_j_done

    # Prepare pointers for inner loop
    # rbx = &B[0][j] = B + j*8, will advance by n*8 each step
    leaq (%r8, %r15, 8), %rbx
    # rax = &A[i][0], will advance by 8 each step
    movq %r13, %rax

    xorpd %xmm0, %xmm0       # accumulator = 0.0
    movq %rdx, %rbp          # p counter = k

L_p_loop:
    movsd (%rax), %xmm1      # A[i][p]
    movsd (%rbx), %xmm2      # B[p][j]
    mulsd %xmm2, %xmm1       # A[i][p] * B[p][j]
    addsd %xmm1, %xmm0       # accumulate
    addq $8, %rax            # next A element
    leaq (%rbx, %rsi, 8), %rbx  # next B element (stride = n)
    decq %rbp
    jnz L_p_loop

    movsd %xmm0, (%r14, %r15, 8)  # C[i][j] = accumulated sum

    incq %r15
    jmp L_j_loop
L_j_done:
    incq %r12
    jmp L_i_loop
L_i_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .note.GNU-stack,"",@progbits
