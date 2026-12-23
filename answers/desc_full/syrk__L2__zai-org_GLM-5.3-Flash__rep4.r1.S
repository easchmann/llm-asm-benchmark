# syrk: C = alpha*A*A^T + beta*C on the lower triangle (j <= i) of C.
# C is n x n, A is n x m, row-major doubles.
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx            # rbx = n
    mov  %rsi, %rbp            # rbp = m
    mov  %rdx, %r12            # r12 = C (base pointer)
    mov  %rcx, %r13            # r13 = A (base pointer)
    # xmm0 = alpha, xmm1 = beta (kept throughout; no calls are made)

    xor  %r14d, %r14d          # i = 0
.Li_loop:
    # r8 = byte address of row i of A: A + i*m*8
    mov  %r14, %rax
    imul %rbp, %rax
    lea  (%r13,%rax,8), %r8

    # r9 = byte address of row i of C: C + i*n*8
    mov  %r14, %rax
    imul %rbx, %rax
    lea  (%r12,%rax,8), %r9

    xor  %r15d, %r15d          # j = 0
.Lj_loop:
    # r10 = byte address of row j of A: A + j*m*8
    mov  %r15, %rax
    imul %rbp, %rax
    lea  (%r13,%rax,8), %r10

    # dot = sum_k A[i][k] * A[j][k]
    vxorpd %xmm2, %xmm2, %xmm2 # dot = 0
    xor  %eax, %eax            # rax = byte offset k*8
    mov  %rbp, %rcx            # rcx = remaining element count
.Lk_loop:
    vmovsd (%r8,%rax), %xmm3   # A[i][k]
    vmovsd (%r10,%rax), %xmm4  # A[j][k]
    vmulsd %xmm4, %xmm3, %xmm3 # A[i][k] * A[j][k]
    vaddsd %xmm3, %xmm2, %xmm2 # dot += product
    add  $8, %rax
    dec  %rcx
    jnz  .Lk_loop

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%r9,%r15,8), %xmm3 # C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3 # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2 # alpha * dot
    vaddsd %xmm3, %xmm2, %xmm2 # alpha*dot + beta*C[i][j]
    vmovsd %xmm2, (%r9,%r15,8) # store C[i][j]

    inc  %r15
    cmp  %r14, %r15            # j <= i ?
    jle  .Lj_loop

    inc  %r14
    cmp  %rbx, %r14            # i < n ?
    jl   .Li_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.Lend_syrk:
    .size syrk, .Lend_syrk - syrk
