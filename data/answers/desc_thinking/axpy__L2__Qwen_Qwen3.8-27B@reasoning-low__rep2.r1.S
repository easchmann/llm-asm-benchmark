    .text
    .p2align 4
    .globl axpy
    .type axpy, @function
axpy:
    # System V ABI: rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a into both lanes of xmm1
    movsd     xmm1, xmm0
    unpcklpd  xmm1, xmm1

    # If fewer than 2 elements, skip to remainder
    cmpq      $2, %rdi
    jl        .Lremainder

.Lmain_loop:
    # y[0..1] = a * x[0..1] + y[0..1]
    movupd    xmm2, (%rsi)
    mulpd     xmm2, xmm1
    addpd     xmm2, (%rdx)
    movupd    (%rdx), xmm2
    addq      $16, %rsi
    addq      $16, %rdx
    subq      $2, %rdi
    cmpq      $2, %rdi
    jge       .Lmain_loop

.Lremainder:
    testq     %rdi, %rdi
    je        .Ldone

    movsd     xmm2, (%rsi)
    mulsd     xmm2, xmm1
    addsd     xmm2, (%rdx)
    movsd     (%rdx), xmm2

.Ldone:
    ret
    .size axpy, .-axpy
