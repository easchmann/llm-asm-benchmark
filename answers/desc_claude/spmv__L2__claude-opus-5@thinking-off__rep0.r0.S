    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # r10 = y  (6 pushes * 8 = 48, +8 ret addr)

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              # r11 = row index i
    movq    (%rdx), %rbx            # rbx = rowptr[0]

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r12    # r12 = rowptr[i+1]
    movq    %rbx, %r13              # r13 = k = rowptr[i]
    movq    %r12, %rbx              # carry start of next row

    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator
    vxorpd  %xmm1, %xmm1, %xmm1     # (unused low lane padding)

    movq    %r12, %r14
    subq    %r13, %r14              # r14 = nnz in this row
    jle     .Lstore                 # empty row -> y[i] = 0

    cmpq    $8, %r14
    jl      .Lscalar_head

    # ---- vector part: process 8 nonzeros per iteration ----
    vxorpd  %ymm2, %ymm2, %ymm2     # acc0
    vxorpd  %ymm3, %ymm3, %ymm3     # acc1

    movq    %r14, %r15
    andq    $-8, %r15               # vectorized count
    addq    %r13, %r15              # r15 = end index for vector loop

.Lvec_loop:
    # first group of 4
    vmovdqu (%rcx,%r13,8), %ymm4            # 4 column indices (long)
    vpcmpeqd %ymm6, %ymm6, %ymm6            # mask = all ones
    vgatherqpd %ymm6, (%r9,%ymm4,8), %ymm5  # x[col[k..k+3]]
    vmulpd  (%r8,%r13,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # second group of 4
    vmovdqu 32(%rcx,%r13,8), %ymm7
    vpcmpeqd %ymm9, %ymm9, %ymm9
    vgatherqpd %ymm9, (%r9,%ymm7,8), %ymm8
    vmulpd  32(%r8,%r13,8), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3

    addq    $8, %r13
    cmpq    %r15, %r13
    jl      .Lvec_loop

    # horizontal reduction
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm0

.Lscalar_head:
    cmpq    %r12, %r13
    jge     .Lstore

.Lscalar_loop:
    movq    (%rcx,%r13,8), %rax     # j = col[k]
    vmovsd  (%r9,%rax,8), %xmm1     # x[j]
    vmulsd  (%r8,%r13,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r13
    cmpq    %r12, %r13
    jl      .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i]
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
