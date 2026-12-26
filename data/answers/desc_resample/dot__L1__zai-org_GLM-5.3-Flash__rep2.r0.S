# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 System V
# Uses only SSE2 (baseline for x86-64).
# Accumulates in blocks of 4 doubles, remainder handled scalar.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    pxor    %xmm0, %xmm0            # acc = 0.0

    movq    %rdi, %rax              # rax = n
    andq    $-4, %rdi               # rdi = n - (n % 4)  (number to do via vectors)
    movq    %rax, %r9
    subq    %rdi, %r9               # r9 = remainder count (0..3)

    testq   %rdi, %rdi
    je      .Lremainder

.Lvector_loop:
    movupd  (%rsi), %xmm1           # x[i..i+1]
    movupd  16(%rsi), %xmm2         # x[i+2..i+3]
    movupd  (%rdx), %xmm3           # y[i..i+1]
    movupd  16(%rdx), %xmm4         # y[i+2..i+3]
    mulpd   %xmm3, %xmm1
    mulpd   %xmm4, %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jne     .Lvector_loop

.Lremainder:
    testq   %r9, %r9
    je      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jne     .Lscalar_loop

.Ldone:
    ret                         # result in xmm0

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
