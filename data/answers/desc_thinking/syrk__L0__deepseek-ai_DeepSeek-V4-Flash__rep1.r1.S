    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # Save arguments
    movq    %rdi, -32(%rbp)    # n
    movq    %rsi, -24(%rbp)    # m
    movq    %rdx, -16(%rbp)    # C
    movq    %rcx, -8(%rbp)     # A
    movsd   %xmm0, -40(%rbp)   # alpha
    movsd   %xmm1, -48(%rbp)   # beta

    # Main loop over i
    xorq    %r12, %r12      # i = 0
.Li_loop:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r12
    jge     .Lend_i_loop

    # Compute row offset for C: i*n
    movq    %r12, %rax
    imulq   -32(%rbp), %rax   # rax = i*n
    leaq    (-16(%rbp),%rax,8), %r13  # r13 = &C[i*n] (using the saved C pointer)

    # But we need to fix this: we saved C at -16(%rbp), and r13 should point to C + i*n*8
    movq    -16(%rbp), %r13
    leaq    (%r13,%rax,8), %r13

    # j = 0 to i — scale by beta (lower triangle)
    xorq    %r14, %r14       # j = 0
.Lbeta_loop:
    movq    %r12, %rax
    cmpq    %rax, %r14
    jg      .Lend_beta_loop

    # Scalar beta scaling
    movsd   -48(%rbp), %xmm0
    movsd   (%r13,%r14,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%r14,8)
    
    incq    %r14
    jmp     .Lbeta_loop

.Lend_beta_loop:

    # Main k loop for alpha * A[i][k] * A[j][k]
    xorq    %r15, %r15       # k = 0
.Lk_loop:
    movq    -24(%rbp), %rax
    cmpq    %rax, %r15
    jge     .Lend_k_loop

    # Load A[i][k]
    movq    %r12, %rax
    imulq   -24(%rbp), %rax   # i*m
    addq    %r15, %rax
    movq    -8(%rbp), %rbx    # A base
    movsd   (%rbx,%rax,8), %xmm0   # a_ik

    # j = 0 to i — inner j loop
    xorq    %r14, %r14       # j = 0
.Lj_loop:
    movq    %r12, %rax
    cmpq    %rax, %r14
    jg      .Lend_j_loop

    # Compute A[j][k] address
    movq    %r14, %rax
    imulq   -24(%rbp), %rax   # j*m
    addq    %r15, %rax
    movq    -8(%rbp), %rbx
    movsd   (%rbx,%rax,8), %xmm1   # A[j][k]

    # Compute alpha * A[i][k] * A[j][k]
    movsd   -40(%rbp), %xmm2   # alpha
    mulsd   %xmm0, %xmm2       # alpha * A[i][k]
    mulsd   %xmm1, %xmm2       # alpha * A[i][k] * A[j][k]

    # C[i*n + j] += result
    movsd   (%r13,%r14,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r13,%r14,8)
    
    incq    %r14
    jmp     .Lj_loop

.Lend_j_loop:

    incq    %r15
    jmp     .Lk_loop

.Lend_k_loop:

    incq    %r12
    jmp     .Li_loop

.Lend_i_loop:

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
