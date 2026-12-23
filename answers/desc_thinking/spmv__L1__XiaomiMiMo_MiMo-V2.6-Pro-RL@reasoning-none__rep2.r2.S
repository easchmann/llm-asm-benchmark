    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %rbx         # y

    testq   %rdi, %rdi
    jle     .Lend

    xorl    %r10d, %r10d           # i

.Lrow:
    # rsi_base = rowptr (rdx); index of element i is i, element i+1 is i+1
    movq    (%rdx, %r10, 8), %r11          # k_start
    movq    8(%rdx, %r10, 8), %r12         # k_end

    vxorpd  %ymm1, %ymm1, %ymm1           # acc (row sum)

    movq    %r12, %r13
    subq    %r11, %r13                     # nnz in row
    jle     .Lstore

    movq    %r11, %rax                     # k

.Livec:
    cmpq    $4, %r13
    jl      .Lscalar

    # gather x[col[k .. k+3]] via vector gather (4 doubles)
    vmovq   (%rcx, %rax, 8), %xmm2
    vpinsrq $1, 8(%rcx, %rax, 8), %xmm2, %xmm2
    vmovq   16(%rcx, %rax, 8), %xmm3
    vpinsrq $1, 24(%rcx, %rax, 8), %xmm3, %xmm3
    vinserti128 $1, %xmm3, %ymm2, %ymm2

    vpcmpeqd %ymm9, %ymm9, %ymm9
    vxorpd  %ymm8, %ymm8, %ymm8
    vgatherqpd %ymm8, (%r9, %ymm2, 8), %ymm9

    vmovupd  (%r8, %rax, 8), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm1      # ymm1 += val * gathered_x

    addq    $4, %rax
    subq    $4, %r13
    jmp     .Livec

.Lscalar:
    testq   %r13, %r13
    jle     .Lstore

.Lsc_loop:
    movsd   (%r8, %rax, 8), %xmm2         # val[k]
    movq    (%rcx, %rax, 8), %r14         # col[k]
    movsd   (%r9, %r14, 8), %xmm3         # x[col[k]]
    vfmadd231sd %xmm3, %xmm2, %xmm1       # xmm1 += val*x
    incq    %rax
    decq    %r13
    jg      .Lsc_loop

.Lstore:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovhlps %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
