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

    # Save n for tail computation
    movq        %rdi, %r8

    # Broadcast scalar a into all four lanes of ymm0
    vpbroadcastsd %xmm0, %ymm0

    # Main loop: process 4 doubles per iteration
    andq        $-4, %r8
    shrq        $2, %r8

.Lmain_loop:
    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vmovupd     (%rdx), %ymm2
    vaddpd      %ymm1, %ymm2, %ymm2
    vmovupd     %ymm2, (%rdx)
    addq        $32, %rsi
    addq        $32, %rdx
    decq        %r8
    jnz         .Lmain_loop

    # Tail: handle remaining (n & 3) elements with scalar ops
    movq        %rdi, %r9
    andq        $3, %r9
    testq       %r9, %r9
    jz          .Ldone

.Ltail_loop:
    movsd       (%rsi), %xmm1
    mulsd       %xmm0, %xmm1
    addsd       (%rdx), %xmm1
    movsd       %xmm1, (%rdx)
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %r9
    jnz         .Ltail_loop

.Ldone:
    ret

    .size axpy, . - axpy
