    .text
    .globl gemm
    .type gemm, @function
    .size gemm, .-gemm

gemm:
    push %rbx
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = ni
    mov %rsi, %r13      # r13 = nj
    mov %rdx, %r14      # r14 = nk
    # rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    movq $0, %r15       # i = 0
.Lloop_i:
    cmp %r12, %r15
    jge .Ldone

    # r10 = &A[i][0] = A + i * nk * 8
    mov %r15, %r10
    imul %r14, %r10
    salq $3, %r10
    add %r8, %r10

    movq $0, %rax       # j = 0
.Lloop_j:
    cmp %r13, %rax
    jge .Lnext_i

    # r11 = &B[0][j] = B + j * 8
    mov %rax, %r11
    salq $3, %r11
    add %r9, %r11

    # Inner loop: accumulate dot product of A row i and B column j
    pxor %xmm2, %xmm2   # sum = 0.0
    mov %r14, %rbx      # k = 0

.Lloop_k:
    movsd (%r10), %xmm3     # xmm3 = A[i][k]
    movsd (%r11), %xmm4     # xmm4 = B[k][j]
    mulsd %xmm4, %xmm3      # xmm3 = A[i][k] * B[k][j]
    addsd %xmm3, %xmm2      # sum += A[i][k] * B[k][j]

    addq $8, %r10              # advance A pointer
    lea (%r11, %r13, 8), %r11  # advance B pointer by nj*8
    incq %rbx
    cmp %r14, %rbx
    jl .Lloop_k

    # C[i][j] = alpha * sum + beta * C[i][j]
    # Compute offset: (i * nj + j) * 8
    mov %r15, %r10
    imul %r13, %r10
    add %rax, %r10
    salq $3, %r10

    movsd (%rcx, %r10, 1), %xmm3   # xmm3 = C[i][j]
    mulsd %xmm1, %xmm3              # xmm3 = beta * C[i][j]
    mulsd %xmm0, %xmm2              # xmm2 = alpha * sum
    addsd %xmm3, %xmm2              # xmm2 = alpha*sum + beta*C[i][j]
    movsd %xmm2, (%rcx, %r10, 1)   # store back

    incq %rax
    jmp .Lloop_j

.Lnext_i:
    incq %r15
    jmp .Lloop_i

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    ret

    .section .note.GNU-stack,"",@progbits
