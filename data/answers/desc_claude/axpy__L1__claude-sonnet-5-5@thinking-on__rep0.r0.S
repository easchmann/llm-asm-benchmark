    .text
    .globl axpy
    .type axpy, @function
axpy:
    movapd  %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2          # broadcast a into both lanes
    cmpq    $4, %rdi
    jl      .Ltail
.Lloop4:
    movupd  (%rsi), %xmm0
    movupd  16(%rsi), %xmm1
    mulpd   %xmm2, %xmm0
    mulpd   %xmm2, %xmm1
    movupd  (%rdx), %xmm3
    movupd  16(%rdx), %xmm4
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm1
    movupd  %xmm0, (%rdx)
    movupd  %xmm1, 16(%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lloop4
.Ltail:
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop1:
    movsd   (%rsi), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop1
.Ldone:
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
