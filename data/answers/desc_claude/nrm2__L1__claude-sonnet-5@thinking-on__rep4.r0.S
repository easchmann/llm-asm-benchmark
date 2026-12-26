    .text
    .globl nrm2
    .type nrm2,@function
nrm2:
    xorpd   %xmm0, %xmm0      # s = 0.0
    xorq    %rax, %rax        # i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Lloop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
