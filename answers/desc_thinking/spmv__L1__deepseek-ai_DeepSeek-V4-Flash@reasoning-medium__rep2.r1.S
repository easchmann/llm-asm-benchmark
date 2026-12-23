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

    movq    16(%rbp), %r10          # y pointer

    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    movq    (%rdx,%r11,8), %r12     # start = rowptr[i]
    movq    8(%rdx,%r11,8), %r13    # end   = rowptr[i+1]

    cmpq    %r12, %r13
    je      .Lstore_zero            # empty row

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorpd   %xmm8, %xmm8            # scalar remainder

    movq    %r12, %rbx              # k = start
    movq    %r13, %rax
    subq    %rbx, %rax              # remaining count
    cmpq    $4, %rax
    jl      .Lscalar_tail

.Lvec_loop:
    vmovupd (%r8,%rbx,8), %ymm1     # val[k..k+3]
    vmovdqu (%rcx,%rbx,8), %ymm2    # col[k..k+3]
    vpcmpeqd %ymm4, %ymm4, %ymm4    # gather mask = all ones
    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3  # x[col[k..k+3]]
    vmulpd  %ymm1, %ymm3, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    addq    $4, %rbx
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jge     .Lvec_loop

.Lscalar_tail:
    cmpq    %rbx, %r13
    jle     .Lreduce_and_store

.Lscalar_loop:
    movsd   (%r8,%rbx,8), %xmm1     # val[k]
    movq    (%rcx,%rbx,8), %rax     # col[k]
    mulsd   (%r9,%rax,8), %xmm1     # val[k] * x[col[k]]
    addsd   %xmm1, %xmm8
    incq    %rbx
    cmpq    %rbx, %r13
    jg      .Lscalar_loop

.Lreduce_and_store:
    vextractf128 $1, %ymm0, %xmm6   # high 128 bits
    vaddpd  %xmm0, %xmm6, %xmm0     # low = a+c, high = b+d
    vunpckhpd %xmm0, %xmm0, %xmm7   # extract high double
    vaddsd  %xmm7, %xmm0, %xmm0     # vector sum = (a+c)+(b+d)
    vaddsd  %xmm8, %xmm0, %xmm0     # add scalar remainder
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
