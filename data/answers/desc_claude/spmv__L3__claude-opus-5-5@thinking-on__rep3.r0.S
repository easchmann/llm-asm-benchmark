# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10          # y (shifted by the push)
    xorl    %r11d, %r11d            # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0
    leaq    -4(%rsi), %rbx          # end - 4

.Lvec:
    cmpq    %rbx, %rax              # while k <= end-4
    jg      .Lred
    vmovdqu (%rcx,%rax,8), %ymm1    # 4 column indices
    vpcmpeqd %ymm2, %ymm2, %ymm2    # all-ones mask
    vgatherqpd %ymm2, (%r9,%ymm1,8), %ymm3
    vmulpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec

.Lred:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i] = acc
    movq    %rsi, %rax              # k = end
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
