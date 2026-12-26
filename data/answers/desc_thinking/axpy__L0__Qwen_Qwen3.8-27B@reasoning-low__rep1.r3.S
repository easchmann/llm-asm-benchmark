    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V ABI:
    #   rdi  = n
    #   xmm0 = a (double)
    #   rsi  = x (const double *)
    #   rdx  = y (double *)

    # Broadcast scalar a into all four lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Split n into full groups of 4 and a remainder (0-3)
    movq    %rdi, %rcx
    andq    $3, %rcx
    shrq    $2, %rdi

    # Main loop: process 4 doubles per iteration
    testq   %rdi, %rdi
    jz      .Ltail

.Lmain:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lmain

    # Tail: process remaining 1-3 doubles
.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

.Ltail_loop:
    vmulsd  (%rsi), %xmm0, %xmm0
    vaddsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
