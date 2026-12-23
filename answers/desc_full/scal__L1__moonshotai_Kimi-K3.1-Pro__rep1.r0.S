    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    # System V ABI: rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx
    movq %rcx, %r8
    shrq $2, %r8              # Number of four-element vectors
    jz .Ltail

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %r8
    jnz .Lvector_loop

.Ltail:
    andq $3, %rcx             # Remaining 0--3 elements
    jz .Ldone

.Lscalar_loop:
    vmulsd (%rsi), %xmm0, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
