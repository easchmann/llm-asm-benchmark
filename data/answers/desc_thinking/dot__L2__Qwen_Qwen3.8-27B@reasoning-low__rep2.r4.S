.code64
.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0 (System V: floating-point return in xmm0)

    xorps   %xmm0, %xmm0

.Lmain:
    cmpq    $2, %rdi
    jl      .Lscalar
    movupd  (%rsi), %xmm1
    movupd  (%rdx), %xmm2
    mulpd   %xmm1, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    jmp     .Lmain

.Lscalar:
    testq   %rdi, %rdi
    jz      .Ldone
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lscalar

.Ldone:
    # Horizontal sum of the two doubles in xmm0
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    ret
    .size dot, .-dot
