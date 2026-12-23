    .text
    .globl axpy
    .type axpy, @function
    .code64

axpy:
    # System V ABI:
    #   %rdi  = n (long)
    #   %xmm0 = a (double)
    #   %rsi  = x (const double *)
    #   %rdx  = y (double *)

    # Save n
    movq    %rdi, %r8

    # Number of pairs to process
    shrq    $1, %r8

    # If no pairs to process, skip main loop
    testq   %r8, %r8
    jz      .Ltail

    # Broadcast a: xmm1 = [a, a]
    movsd   %xmm0, %xmm1
    shufpd  $0x44, %xmm1, %xmm1

    # Main loop: 2 doubles per iteration
.Lmain:
    movupd  (%rsi), %xmm2
    mulpd   %xmm1, %xmm2
    addpd   (%rdx), %xmm2
    movupd  %xmm2, (%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %r8
    jnz     .Lmain

.Ltail:
    # Handle remaining element if n is odd
    testq   $1, %rdi
    jz      .Ldone

    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rdx), %xmm2
    movsd   %xmm2, (%rdx)

.Ldone:
    ret

    .size axpy, . - axpy
