    .text
    .globl scal
    .type  scal, @function

scal:
    # Broadcast the scalar factor a into all four lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

    # rcx = number of 4-double vector blocks.
    movq    %rdi, %rcx
    shrq    $2, %rcx

    # rdx = number of remaining doubles.
    movq    %rdi, %rdx
    andq    $3, %rdx

    # Main loop: process four doubles per iteration.
    testq   %rcx, %rcx
    je      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)

    addq    $32, %rsi
    decq    %rcx
    jne     .Lvector_loop

.Lremainder:
    # Tail loop: process zero to three doubles, one at a time.
    testq   %rdx, %rdx
    je      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rdx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
