    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1

    # Process four doubles per iteration.
    movq %rdi, %rcx
    shrq $2, %rcx
    jz .Ltail_setup

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rcx
    jne .Lvector_loop

.Ltail_setup:
    andq $3, %rdi
    jz .Ldone

    .p2align 4
.Lscalar_loop:
    vmulsd (%rsi), %xmm0, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rdi
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
