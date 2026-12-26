    .text
    .globl axpy
    .type  axpy, @function
    .code64

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Decompose n: r8 = n/2, rdi = n%2
    movq    %rdi, %r8
    shrq    $1, %r8
    andq    $1, %rdi

    # Main loop: 2 doubles per iteration
.Lmain_loop:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    addpd   (%rdx), %xmm1
    movupd  %xmm1, (%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %r8
    jnz     .Lmain_loop

    # Tail: handle remaining 1 element
    testq   %rdi, %rdi
    je      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)

.Ldone:
    ret

    .size axpy, .-axpy
