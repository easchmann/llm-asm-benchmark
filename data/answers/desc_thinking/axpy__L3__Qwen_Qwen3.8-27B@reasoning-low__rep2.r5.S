    .text
    .globl axpy
    .type  axpy, @function
    .code64

axpy:
    # System V ABI: rdi=n, xmm0=a, rsi=x, rdx=y

    # Compute iteration counts
    movq    %rdi, %r8
    andq    $1, %rdi        # rdi = n % 2
    shrq    $1, %r8         # r8  = n / 2

    # Main loop: process 2 doubles per iteration
.Lmain_loop:
    testq   %r8, %r8
    je      .Ltail
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    addpd   (%rdx), %xmm1
    movupd  %xmm1, (%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %r8
    jmp     .Lmain_loop

    # Tail: process remaining single element if n is odd
.Ltail:
    testq   %rdi, %rdi
    je      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)

.Ldone:
    ret

    .size axpy, .-axpy
