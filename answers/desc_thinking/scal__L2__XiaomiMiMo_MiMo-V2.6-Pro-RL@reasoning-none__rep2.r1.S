    .text
    .globl scal
    .type scal, @function
scal:
    # n (long)    -> %rdi
    # a (double)  -> %xmm0
    # x (double*) -> %rsi

    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx
    shrq $2, %rcx
    andq $3, %rdi

    testq %rcx, %rcx
    jz .remainder

.align 16
.loop_vec:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .loop_vec

.remainder:
    testq %rdi, %rdi
    jz .done

.align 16
.loop_scalar:
    vmulsd (%rsi), %xmm0, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .loop_scalar

.done:
    vzeroupper
    ret

    .size scal, .-scal
