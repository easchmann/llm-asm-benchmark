    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    # Broadcast a to all four lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

    # Process four doubles per iteration.
    movq %rdi, %rcx
    shrq $2, %rcx
    jz .Ltail_test

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .Lvector_loop

.Ltail_test:
    # Handle the remaining zero to three elements.
    andq $3, %rdi
    jz .Ldone

.Ltail_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
