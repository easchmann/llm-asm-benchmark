# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
# y is the 7th argument, passed on the stack at [rsp+8] on entry.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    movq    8(%rsp), %r10        # r10 = y pointer

    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorq    %r11, %r11           # i = 0
    movq    (%rdx), %r13         # r13 = rowptr[0] = k start for row 0

.Lrow_loop:
    cmpq    %rdi, %r11
    jge     .Lend_rows

    movq    %r13, %rax           # rax = k = rowptr[i]
    movq    8(%rdx,%r11,8), %r13 # r13 = rowptr[i+1]
    movq    %r13, %r14
    subq    %rax, %r14           # r14 = count of nonzeros in row

    vxorpd  %xmm0, %xmm0, %xmm0  # scalar accumulator (low lane of xmm0)
    vxorpd  %ymm1, %ymm1, %ymm1  # vector accumulator (4 doubles)

    cmpq    $4, %r14
    jl      .Lscalar_loop

.Lvec_loop:
    cmpq    $4, %r14
    jl      .Lscalar_loop

    # load 4 column indices (col[k..k+3])
    movq    (%rcx,%rax,8), %r12
    movq    8(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r12,8), %xmm2
    vmovsd  (%r9,%r15,8), %xmm3
    movq    16(%rcx,%rax,8), %r12
    movq    24(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r12,8), %xmm4
    vmovsd  (%r9,%r15,8), %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2   # [x0, x1]
    vunpcklpd %xmm5, %xmm4, %xmm4   # [x2, x3]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # [x0,x1,x2,x3]

    vmovupd (%r8,%rax,8), %ymm3     # val[k..k+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %rax
    subq    $4, %r14
    jmp     .Lvec_loop

.Lscalar_loop:
    testq   %r14, %r14
    jz      .Lreduce

    movq    (%rcx,%rax,8), %r12
    vmovsd  (%r9,%r12,8), %xmm2
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rax
    decq    %r14
    jmp     .Lscalar_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1      # xmm1 = [a0+a2, a1+a3]
    vhaddpd %xmm1, %xmm1, %xmm1      # xmm1[0] = a0+a1+a2+a3
    vaddsd  %xmm0, %xmm1, %xmm0      # add scalar tail sum
    vmovsd  %xmm0, (%r10,%r11,8)

    incq    %r11
    jmp     .Lrow_loop

.Lend_rows:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.Ldone:
    ret

    .size spmv, .-spmv
