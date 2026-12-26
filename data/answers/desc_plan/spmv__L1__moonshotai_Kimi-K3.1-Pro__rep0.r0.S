    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10           # y
    pushq   %rbx
    xorl    %r11d, %r11d            # i = 0

.Lrow_test:
    cmpq    %rdi, %r11
    jge     .Ldone

    movq    (%rdx,%r11,8), %rax     # k = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi
    subq    %rax, %rsi              # remaining = rowptr[i+1] - k
    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums

.Lvector_test:
    cmpq    $4, %rsi
    jl      .Lreduce

    vmovupd (%r8,%rax,8), %ymm1     # val[k..k+3]
    vmovdqu (%rcx,%rax,8), %ymm2    # col[k..k+3]
    vpcmpeqd %ymm4, %ymm4, %ymm4    # all-ones gather mask
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    subq    $4, %rsi
    jmp     .Lvector_test

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rsi, %rsi
    jz      .Lstore

.Ltail:
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    decq    %rsi
    jnz     .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .Lrow_test

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
