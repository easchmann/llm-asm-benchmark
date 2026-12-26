    .text
    .p2align 4
    .globl axpy
    .type axpy, @function
axpy:
    # System V ABI: rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a into both lanes of xmm1
    movsd     %xmm0, %xmm1
    unpcklpd  %xmm1, %xmm1

    # If fewer than 2 elements, skip to remainder
    cmpq      $2, %rdi
    jl        .Lremainder

.Lmain_loop:
    # y[0..1] = a * x[0..1] + y[0..1]
    movupd    (%rsi), %xmm2
    mulpd     %xmm1, %xmm2
    addpd     (%rdx), %xmm2
    movupd    %xmm2, (%rdx)
    addq      $16, %rsi
    addq      $16, %rdx
    subq      $2, %rdi
    cmpq      $2, %rdi
    jge       .Lmain_loop

.Lremainder:
    testq     %rdi, %rdi
    je        .Ldone

    movsd     (%rsi), %xmm2
    mulsd     %xmm1, %xmm2
    addsd     (%rdx), %xmm2
    movsd     %xmm2, (%rdx)

.Ldone:
    ret
    .size axpy, .-axpy
