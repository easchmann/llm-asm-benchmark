.text
.globl syrk
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    movsd %xmm0, -8(%rbp)   # store alpha
    movsd %xmm1, -16(%rbp)  # store beta

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12         # n
    movq %rsi, %r13         # m
    movq %rdx, %r14         # C
    movq %rcx, %r15         # A

    xorl %r8d, %r8d         # i = 0
.L_i_loop:
    cmpq %r12, %r8
    jge .L_end_i

    # compute &A[i][0] = A + i*m*8
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r10

    # compute &C[i][0] = C + i*n*8
    movq %r8, %r11
    imulq %r12, %r11
    leaq (%r14,%r11,8), %r11

    xorl %r9d, %r9d         # j = 0
.L_j_loop:
    cmpq %r8, %r9
    jg .L_end_j

    # compute &A[j][0] = A + j*m*8
    movq %r9, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rdi

    # dot product of row_i and row_j
    movq %r13, %rcx         # k = m
    xorpd %xmm0, %xmm0      # sum = 0.0
    movq %r10, %rsi         # row_i pointer

.L_k_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .L_k_loop

    # C[i][j] = alpha*sum + beta*C[i][j]
    # address of C[i][j] = &C[i][0] + j*8
    leaq (%r11,%r9,8), %rdx

    movsd -8(%rbp), %xmm1   # alpha
    mulsd %xmm1, %xmm0      # alpha * sum

    movsd -16(%rbp), %xmm2  # beta
    movsd (%rdx), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, (%rdx)

    incq %r9
    jmp .L_j_loop
.L_end_j:
    incq %r8
    jmp .L_i_loop
.L_end_i:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret
