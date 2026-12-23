    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n
    # rsi = x
    # return in xmm0

    movq    %rdi, %rax
    testq   %rax, %rax
    jle     .Ldone

    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx          # loop counter i = 0

.Lloop:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Lloop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
