.code64
.globl nrm2
.type nrm2, @function
.text
nrm2:
    mov     %rdi, %rax
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    cmp     $4, %rax
    jb      .Ltail

.Lmain:
    movupd  (%rsi), %xmm2
    movupd  16(%rsi), %xmm3
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    add     $32, %rsi
    sub     $4, %rax
    cmp     $4, %rax
    jae     .Lmain

.Ltail:
    test    %rax, %rax
    jz      .Lcombine

    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    dec     %rax
    jz      .Lcombine

    movsd   8(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    dec     %rax
    jz      .Lcombine

    movsd   16(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Lcombine:
    addpd   %xmm1, %xmm0
    shufpd  $1, %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
