    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorl    %eax, %eax              # index
    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = n rounded down to multiple of 4
    jz      2f
1:
    movupd  (%rsi,%rax,8), %xmm2
    movupd  16(%rsi,%rax,8), %xmm3
    movupd  (%rdx,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm4, %xmm2
    mulpd   %xmm5, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      1b
2:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0            # horizontal sum in xmm0 low
    cmpq    %rdi, %rax
    jae     4f
3:
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      3b
4:
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
