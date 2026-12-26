    .text
    .globl scal
    .type scal, @function

// void scal(long n, double a, double *x)
// rdi = n, xmm0 = a, rsi = x

scal:
    // broadcast a to both lanes of xmm0
    unpcklpd %xmm0, %xmm0

    // number of 2-element chunks
    mov %rdi, %rcx
    shrq $1, %rcx
    test %rcx, %rcx
    jz .Lscalar_only

.Lvector_loop:
    movupd (%rsi), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rsi)
    addq $16, %rsi
    dec %rcx
    jne .Lvector_loop

.Lscalar_only:
    // handle last element if n is odd
    test $1, %rdi
    jz .Ldone
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
