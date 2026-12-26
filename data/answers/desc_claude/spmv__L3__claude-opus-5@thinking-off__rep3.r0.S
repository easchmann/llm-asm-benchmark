    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# 8(%rsp) = y  (at entry)

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # y
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              # i = 0
    movq    (%rdx), %rax            # start = rowptr[0]

.Lrow_loop:
    movq    8(%rdx,%r11,8), %rbx    # end = rowptr[i+1]
    movq    %rax, %r12              # j = start
    vxorpd  %xmm0, %xmm0, %xmm0     # acc scalar
    vxorpd  %ymm1, %ymm1, %ymm1     # acc vector

    movq    %rbx, %r13
    subq    %r12, %r13              # count
    jle     .Lrow_store

    # vectorized part: process 4 at a time
    movq    %r13, %r14
    andq    $-4, %r14               # count rounded down to multiple of 4
    addq    %r12, %r14              # limit for vector loop
    cmpq    %r14, %r12
    jge     .Lscalar_head

.Lvec_loop:
    # gather 4 x values using col indices
    movq    (%rcx,%r12,8), %r15
    vmovsd  (%r9,%r15,8), %xmm2
    movq    8(%rcx,%r12,8), %r15
    vmovhpd (%r9,%r15,8), %xmm2, %xmm2
    movq    16(%rcx,%r12,8), %r15
    vmovsd  (%r9,%r15,8), %xmm3
    movq    24(%rcx,%r12,8), %r15
    vmovhpd (%r9,%r15,8), %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2

    vmovupd (%r8,%r12,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $4, %r12
    cmpq    %r14, %r12
    jl      .Lvec_loop

.Lscalar_head:
    cmpq    %rbx, %r12
    jge     .Lreduce

.Lscalar_loop:
    movq    (%rcx,%r12,8), %r15
    vmovsd  (%r9,%r15,8), %xmm2
    vmulsd  (%r8,%r12,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r12
    cmpq    %rbx, %r12
    jl      .Lscalar_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %rbx, %rax              # start of next row = end of this row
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

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
