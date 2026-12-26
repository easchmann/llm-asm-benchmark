    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx
    shrq $2, %rcx                 # number of four-element blocks
    jz .Ltail

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .Lvector_loop

.Ltail:
    andq $3, %rdi                 # remaining elements: 0 through 3
    jz .Ldone

.Ltail_loop:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
