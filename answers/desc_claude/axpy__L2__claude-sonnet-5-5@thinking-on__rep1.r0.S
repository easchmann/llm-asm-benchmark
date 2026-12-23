    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    unpcklpd %xmm0, %xmm0          # broadcast a to both lanes
    movq    %rdi, %rcx
    shrq    $2, %rcx               # number of 4-element blocks
    jz      .Ltail
.Lloop4:
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd  (%rdx), %xmm3
    movupd  16(%rdx), %xmm4
    addpd   %xmm3, %xmm1
    addpd   %xmm4, %xmm2
    movupd  %xmm1, (%rdx)
    movupd  %xmm2, 16(%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4
.Ltail:
    andq    $3, %rdi               # remaining elements
    jz      .Ldone
.Lloop1:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop1
.Ldone:
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
