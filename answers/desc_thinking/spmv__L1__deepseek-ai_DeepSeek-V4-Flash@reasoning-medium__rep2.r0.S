    .text
    .globl  spmv
# void spmv(long nrows, long ncols, const long *rowptr,
#          const long *col, const double *val,
#          const double *x, double *y)
# System V AMD64, AT&T syntax
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # y is the 7th argument, at 16(%rbp) after prologue
    movq    16(%rbp), %r10          # y pointer

    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi              # nrows <= 0? (should be >=1, but safe)
    jle     .Ldone

.Lrow_loop:
    # start = rowptr[i], end = rowptr[i+1]
    movq    (%rdx,%r11,8), %r12     # start
    movq    8(%rdx,%r11,8), %r13    # end

    # empty row?
    cmpq    %r12, %r13
    je      .Lstore_zero

    # zero the accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # vector sum
    xorpd   %xmm5, %xmm5            # scalar remainder sum

    movq    %r12, %rbx              # k = start
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lscalar_tail           # fewer than 4 elements

.Lvec_loop:
    # load 4 val[k..k+3]
    vmovupd (%r8,%rbx,8), %ymm1
    # load 4 col[k..k+3] (64-bit each)
    vmovdqu (%rcx,%rbx,8), %ymm2

    # mask for gather: all lanes valid (4 lanes)
    vpcmpeqd %ymm4, %ymm4, %ymm4
    # gather x[col[k]] into ymm3
    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3

    # multiply and accumulate
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    addq    $4, %rbx
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jge     .Lvec_loop

.Lscalar_tail:
    # handle remaining 0..3 elements
    cmpq    %rbx, %r13
    jle     .Lreduce_and_store

.Lscalar_loop:
    movsd   (%r8,%rbx,8), %xmm1     # val[k]
    movq    (%rcx,%rbx,8), %rax     # col[k]
    mulsd   (%r9,%rax,8), %xmm1     # * x[col[k]]
    addsd   %xmm1, %xmm5
    incq    %rbx
    cmpq    %rbx, %r13
    jg      .Lscalar_loop

.Lreduce_and_store:
    # horizontally reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm6   # high 128 bits
    vaddpd  %xmm0, %xmm6, %xmm0     # xmm0 = [a+c, b+d]
    vunpckhpd %xmm0, %xmm0, %xmm7   # extract high element
    vaddsd  %xmm7, %xmm0, %xmm0     # sum of vector part

    vaddsd  %xmm5, %xmm0, %xmm0     # add scalar remainder
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    jmp     .Lnext_row

.Lstore_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = 0.0

.Lnext_row:
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spmv, .-spmv
