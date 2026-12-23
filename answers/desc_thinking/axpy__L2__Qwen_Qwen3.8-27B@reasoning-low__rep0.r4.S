.globl axpy
.type axpy, @function

axpy:
    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y

    # Save n for odd/even tail check
    mov     %rdi, %r8

    # Build [a, a] in xmm1 for packed multiply
    movapd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1

    # Main loop: 2 doubles (16 bytes) per iteration
    shr     $1, %rdi

1:
    movupd  (%rsi), %xmm2
    mulpd   %xmm1, %xmm2
    addpd   (%rdx), %xmm2
    movupd  %xmm2, (%rdx)
    add     $16, %rsi
    add     $16, %rdx
    dec     %rdi
    jnz     1b

    # Tail: one remaining element if n is odd
    test    %edi, $1
    jz      2f

    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rdx), %xmm2
    movsd   %xmm2, (%rdx)

2:
    ret
