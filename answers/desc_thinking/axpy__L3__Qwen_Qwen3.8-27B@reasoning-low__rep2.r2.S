    .text
    .globl axpy
    .type  axpy, @function
    .code64

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Decompose n: r8 = n/2, rdi = n%2
    mov     r8, rdi
    shr     r8, $1
    and     rdi, $1

    # Main loop: 2 doubles per iteration
    .Lmain_loop:
    movupd  xmm1, (rsi)
    mulpd   xmm1, xmm0
    addpd   xmm1, (rdx)
    movupd  (rdx), xmm1
    add     rsi, $16
    add     rdx, $16
    dec     r8
    jnz     .Lmain_loop

    # Tail: handle remaining 1 element
    test    rdi, rdi
    je      .Ldone
    movsd   xmm1, (rsi)
    mulsd   xmm1, xmm0
    addsd   (rdx), xmm1

    .Ldone:
    ret

    .size axpy, .-axpy
