    .text
    .p2align 4
    .globl spmv
    .type spmv, @function
spmv:
    # Fetch the seventh argument before modifying the stack pointer.
    movq    8(%rsp), %r11

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %rbx              # col
    movq    %r8,  %rbp              # val
    movq    %r9,  %r12              # x
    movq    %r11, %r13              # current y pointer
    movq    %rdx, %r14              # current rowptr pointer
    leaq    (%rdx,%rdi,8), %r15     # &rowptr[nrows]

.Lrow_loop:
    movq    (%r14), %rax            # j = rowptr[i]
    movq    8(%r14), %r10           # e = rowptr[i+1]
    addq    $8, %r14

    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums

    # v = j + ((e - j) & ~3), the endpoint of complete groups of four.
    movq    %r10, %r11
    subq    %rax, %r11
    andq    $-4, %r11
    addq    %rax, %r11

    cmpq    %r11, %rax
    jae     .Lreduce

.Lvector_loop:
    vmovdqu (%rbx,%rax,8), %ymm4    # four 64-bit column indices
    vmovupd (%rbp,%rax,8), %ymm1    # four matrix values

    # Gather x[col[j+k]] for k = 0..3.  The gather clears its mask,
    # so create a fresh all-enabled mask for every iteration.
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm3, (%r12,%ymm4,8), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvector_loop

.Lreduce:
    # Reduce four partial sums to the low double of XMM0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_test:
    cmpq    %r10, %rax
    jae     .Lstore

    movq    (%rbx,%rax,8), %rcx     # scalar column index
    vmovsd  (%rbp,%rax,8), %xmm1
    vmulsd  (%r12,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rax
    jmp     .Ltail_test

.Lstore:
    vmovsd  %xmm0, (%r13)
    addq    $8, %r13

    cmpq    %r15, %r14
    jne     .Lrow_loop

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
