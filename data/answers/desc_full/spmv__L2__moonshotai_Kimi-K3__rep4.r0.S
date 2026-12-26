/* spmv: y = M x for CSR sparse matrix M
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, [rsp+8] = y (7th argument on the stack)
 */
    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    movq    24(%rsp), %r10          # y (7th argument)

    xorl    %eax, %eax              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lrow_loop:
    movq    (%rdx,%rax,8), %r11     # start = rowptr[i]
    movq    8(%rdx,%rax,8), %rsi    # end   = rowptr[i+1]
    subq    %r11, %rsi              # nnz   = end - start (may be 0)
    leaq    (%r8,%r11,8), %rbx      # valptr = val + start
    leaq    (%rcx,%r11,8), %r11     # colptr = col + start

    vxorpd  %ymm0, %ymm0, %ymm0     # row accumulator = {0,0,0,0}

    cmpq    $4, %rsi
    jl      .Lreduce

    .p2align 4
.Lvec_loop:                         # process 4 nonzeros per iteration
    vmovdqu (%r11), %ymm1           # col[k..k+3] (64-bit indices)
    vpcmpeqd %ymm3, %ymm3, %ymm3    # gather mask = all ones
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2   # x[col[k..k+3]]
    vmulpd  (%rbx), %ymm2, %ymm2    # val[k..k+3] * x[col[k..k+3]]
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %rbx
    subq    $4, %rsi
    cmpq    $4, %rsi
    jge     .Lvec_loop

.Lreduce:                           # horizontal sum of ymm0 -> low double of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rsi, %rsi              # remaining 0..3 nonzeros
    jle     .Lstore

    .p2align 4
.Ltail_loop:
    movq    (%r11), %r12            # column index
    vmovsd  (%rbx), %xmm1           # val[k]
    vmulsd  (%r9,%r12,8), %xmm1, %xmm1   # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r11
    addq    $8, %rbx
    decq    %rsi
    jnz     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)    # y[i] = sum
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
