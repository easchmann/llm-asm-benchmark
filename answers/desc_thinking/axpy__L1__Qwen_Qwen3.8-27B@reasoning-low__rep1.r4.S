    .text
    .globl axpy
    .type axpy, @function
    .code64

axpy:
    # System V ABI:
    #   %rdi  = n
    #   %xmm0 = a
    #   %rsi  = x (const double *)
    #   %rdx  = y (double *)

    # Save n
    movq    %rdi, %r8

    # Broadcast scalar a into both 64-bit lanes of xmm1
    movsd   %xmm0, %xmm1
    shufpd  $0x44, %xmm1, %xmm1     # xmm1 = [a, a]

    # Main loop: process 2 doubles per iteration
    shrq    $1, %r8                  # r8 = n / 2

.Lmain_loop:
    movupd  (%rsi), %xmm2
    mulpd   %xmm1, %xmm2
    addpd   (%rdx), %xmm2
    movupd  %xmm2, (%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %r8
    jnz     .Lmain_loop

    # Tail: handle remaining element if n is odd
    movq    %rdi, %r9
    andq    $1, %r9
    testq   %r9, %r9
    jz      .Ldone

    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rdx), %xmm2
    movsd   %xmm2, (%rdx)

.Ldone:
    ret

    .size axpy, . - axpy
