    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    unpcklpd %xmm0, %xmm0          # broadcast a to both lanes

    cmpq $8, %rdi
    jb   .Ltail2

.Lloop8:
    movupd   (%rsi), %xmm1
    movupd 16(%rsi), %xmm2
    movupd 32(%rsi), %xmm3
    movupd 48(%rsi), %xmm4
    mulpd    %xmm0, %xmm1
    mulpd    %xmm0, %xmm2
    mulpd    %xmm0, %xmm3
    mulpd    %xmm0, %xmm4
    movupd   (%rdx), %xmm5
    movupd 16(%rdx), %xmm6
    movupd 32(%rdx), %xmm7
    movupd 48(%rdx), %xmm8
    addpd    %xmm5, %xmm1
    addpd    %xmm6, %xmm2
    addpd    %xmm7, %xmm3
    addpd    %xmm8, %xmm4
    movupd   %xmm1, (%rdx)
    movupd   %xmm2, 16(%rdx)
    movupd   %xmm3, 32(%rdx)
    movupd   %xmm4, 48(%rdx)
    addq $64, %rsi
    addq $64, %rdx
    subq $8, %rdi
    cmpq $8, %rdi
    jae  .Lloop8

.Ltail2:
    cmpq $2, %rdi
    jb   .Ltail1
.Lloop2:
    movupd (%rsi), %xmm1
    mulpd  %xmm0, %xmm1
    movupd (%rdx), %xmm2
    addpd  %xmm2, %xmm1
    movupd %xmm1, (%rdx)
    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rdi
    cmpq $2, %rdi
    jae  .Lloop2

.Ltail1:
    testq %rdi, %rdi
    jz   .Ldone
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)

.Ldone:
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
