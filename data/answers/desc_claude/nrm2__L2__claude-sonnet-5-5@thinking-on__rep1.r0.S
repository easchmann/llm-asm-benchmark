    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    mov     %rdi, %rcx
    shr     $2, %rcx
    jz      .Ltail_start
.Lloop:
    movupd  (%rsi), %xmm2
    movupd  16(%rsi), %xmm3
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    add     $32, %rsi
    dec     %rcx
    jnz     .Lloop
.Ltail_start:
    and     $3, %rdi
    jz      .Ldone
.Ltail:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %rsi
    dec     %rdi
    jnz     .Ltail
.Ldone:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
