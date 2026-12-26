    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi   = n
    #   xmm0  = a
    #   rsi   = x
    #   rdx   = y

    # Broadcast a to all four lanes of ymm0.  Its low lane remains
    # available in xmm0 for the scalar tail.
    vbroadcastsd %xmm0, %ymm0

    # Process four doubles per iteration.
    movq %rdi, %rcx
    shrq $2, %rcx
    jz .Ltail_setup

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvector_loop

.Ltail_setup:
    andq $3, %rdi
    jz .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
