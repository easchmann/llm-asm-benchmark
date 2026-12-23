    .text
    .globl spmv
    .type spmv, @function

spmv:
    # args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp after push) ... 
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # sp is now rsp_orig-40; the spilled y arg is at 8+7*8 = 64(%rsp)
    movq    64(%rsp), %rbp         # y

    testq   %rdi, %rdi
    jle     .Lend

    xorl    %r10d, %r10d           # i = 0

.Lrow:
    movq    (%rdx, %r10, 8), %r11          # k_start = rowptr[i]
    movq    8(%rdx, %r10, 8), %r12         # k_end = rowptr[i+1]

    vxorpd  %ymm1, %ymm1, %ymm1           # acc

    movq    %r12, %r13
    subq    %r11, %r13                     # nnz
    jle     .Lstore

    movq    %r11, %rax                     # k

.Livec:
    cmpq    $4, %r13
    jl      .Lscalar

    # build index vector [col[k],col[k+1],col[k+2],col[k+3]] as 4 x int64
    vmovq   (%rcx, %rax, 8), %xmm2
    vpinsrq $1, 8(%rcx, %rax, 8), %xmm2, %xmm2
    vmovq   16(%rcx, %rax, 8), %xmm3
    vpinsrq $1, 24(%rcx, %rax, 8), %xmm3, %xmm3
    vinserti128 $1, %xmm3, %ymm2, %ymm2

    vpcmpeqd %ymm9, %ymm9, %ymm9
    vxorpd  %ymm8, %ymm8, %ymm8
    vgatherqpd %ymm8, (%r9, %ymm2, 8), %ymm9   # quad: vpgatherqq (%rax,%xmm1,8),%ymm7,%ymm8

    vmovupd  (%r8, %rax, 8), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm1

    addq    $4, %rax
    subq    $4, %r13
    jmp     .Livec

.Lscalar:
    testq   %r13, %r13
    jle     .Lstore

.Lsc_loop:
    movsd   (%r8, %rax, 8), %xmm2         # val[k]
    movq    (%rcx, %rax, 8), %r12         # col[k]
    movsd   (%r9, %r12, 8), %xmm3         # x[col[k]]
    vfmadd231sd %xmm3, %xmm2, %xmm1
    incq    %rax
    decq    %r13
    jg      .Lsc_loop

.Lstore:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovhlps %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Lend:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
