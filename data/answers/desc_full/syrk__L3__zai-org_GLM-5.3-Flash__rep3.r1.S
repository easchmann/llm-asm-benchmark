# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C = beta*C + alpha * A*A^T   for the lower triangle of C (j <= i), row-major.
#
# System V AMD64 args:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Registers used:
#   rbx = i, rbp = j, r12 = &A[i*m], r13 = &C[i*n], r14 = &A[j*m],
#   r8/r9/rax = k-loop pointers/counter,
#   ymm10 = alpha broadcast, ymm11 = beta broadcast,
#   ymm0/xmm0 = vector accumulator, xmm1 = scalar (tail) accumulator,
#   xmm2, xmm3 = temporaries.

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vbroadcastsd %xmm0, %ymm10         # ymm10 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm11         # ymm11 = beta in all lanes

    xorl    %ebx, %ebx                 # i = 0
.Li_loop:
    # r12 = A + i*m  (row i of A)
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r12
    # r13 = C + i*n  (row i of C)
    movq    %rbx, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %r13

    xorl    %ebp, %ebp                 # j = 0
.Lj_loop:
    # r14 = A + j*m  (row j of A)
    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r14

    # dot product of row i and row j of A, scaled by alpha:
    #   vector accumulator ymm0 accumulates sum(alpha*A[i][k]) * A[j][k]
    #   scalar accumulator xmm1 accumulates sum(alpha*A[i][k]) * A[j][k]
    #   (the alpha factor is applied exactly once in each accumulator)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1
    movq    %rsi, %rax                 # k = m
    movq    %r12, %r8                  # pa = &A[i][0]
    movq    %r14, %r9                  # pb = &A[j][0]
.Lk_vec:
    cmpq    $4, %rax
    jl      .Lk_tail
    vmovupd (%r8), %ymm2
    vmulpd  %ymm10, %ymm2, %ymm2       # alpha * A[i][k..k+3]
    vfmadd231pd (%r9), %ymm2, %ymm0    # acc += (alpha*A[i]) * A[j]
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rax
    jmp     .Lk_vec
.Lk_tail:
    testq   %rax, %rax
    je      .Lk_done
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2       # alpha * A[i][k]
    vmovsd  (%r9), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1    # tail += (alpha*A[i][k]) * A[j][k]
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jmp     .Lk_tail
.Lk_done:
    # horizontal sum of ymm0 -> xmm0[63:0]
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    # add the alpha-scaled scalar tail (already includes alpha exactly once)
    vaddsd  %xmm1, %xmm0, %xmm0
    # result = beta*C[i][j] + acc
    vmovsd  (%r13,%rbp,8), %xmm3
    vfmadd231sd %xmm3, %xmm11, %xmm0   # acc = beta*C_ij + acc
    vmovsd  %xmm0, (%r13,%rbp,8)       # store back into C (lower triangle only)

    incq    %rbp                       # j++
    cmpq    %rbx, %rbp
    jle     .Lj_loop                   # while (j <= i)

    incq    %rbx                       # i++
    cmpq    %rdi, %rbx
    jl      .Li_loop                   # while (i < n)

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk
