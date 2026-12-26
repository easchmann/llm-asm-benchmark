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

    mov  %rdi, %rbx            # rbx = n
    mov  %rsi, %rbp            # rbp = m
    mov  %rdx, %r12            # r12 = C
    mov  %rcx, %r13            # r13 = A
    # xmm0 = alpha, xmm1 = beta (kept throughout)

    xor  %r14d, %r14d          # i = 0
.Li_loop:
    # r8 = A + i*m  (row i of A, byte address)
    mov  %r14, %rax
    imul %rbp, %rax
    lea  (%r13,%rax,8), %r8    # r8 = Arow_i

    # r9 = C + i*n  (row i of C)
    mov  %r14, %rax
    imul %rbx, %rax
    lea  (%r12,%rax,8), %r9    # r9 = Crow_i

    xor  %r10d, %r10d          # j = 0
.Lj_loop:
    # r11 = A + j*m  (row j of A)
    mov  %r10, %rax
    imul %rbp, %rax
    lea  (%r13,%rax,8), %r11   # r11 = Arow_j

    # dot product of Arow_i and Arow_j over m elements
    vxorpd %xmm2, %xmm2, %xmm2 # acc = 0
    xor  %eax, %eax            # rax = byte offset k*8
    mov  %rbp, %rcx            # rcx = remaining elements
.Lk_vec:
    cmp  $4, %rcx
    jl   .Lk_tail
    vmovupd (%r8,%rax), %xmm3
    vmovupd (%r11,%rax), %xmm4
    vmulpd %xmm4, %xmm3, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    add  $32, %rax
    sub  $4, %rcx
    jmp  .Lk_vec
.Lk_tail:
    test %rcx, %rcx
    jz   .Lk_hsum
.Lk_scalar:
    vmovsd (%r8,%rax), %xmm3
    vmovsd (%r11,%rax), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add  $8, %rax
    dec  %rcx
    jnz  .Lk_scalar
.Lk_hsum:
    # horizontal sum of xmm2 lanes into lane 0
    vunpckhpd %xmm2, %xmm2, %xmm3   # xmm3 low 64 = high 64 of xmm2
    vaddsd %xmm3, %xmm2, %xmm2      # xmm2 low = dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%r9,%r10,8), %xmm3      # load C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3      # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2      # alpha * dot
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r10,8)      # store C[i][j]

    inc  %r10
    cmp  %r14, %r10                 # j <= i ?
    jle  .Lj_loop

    inc  %r14
    cmp  %rbx, %r14                 # i < n ?
    jl   .Li_loop

    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.Lend_syrk:
    .size syrk, .Lend_syrk - syrk
