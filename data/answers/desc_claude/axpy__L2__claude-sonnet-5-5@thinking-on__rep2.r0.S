    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    unpcklpd %xmm0, %xmm0          # broadcast a into both lanes
1:
    cmpq    $4, %rdi
    jl      2f
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    movupd  (%rdx), %xmm3
    movupd  16(%rdx), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    addpd   %xmm3, %xmm1
    addpd   %xmm4, %xmm2
    movupd  %xmm1, (%rdx)
    movupd  %xmm2, 16(%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     1b
2:
    testq   %rdi, %rdi
    jz      4f
3:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     3b
4:
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
