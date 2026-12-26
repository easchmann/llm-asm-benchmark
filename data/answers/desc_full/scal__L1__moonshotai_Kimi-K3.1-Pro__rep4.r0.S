    .text
    .globl scal
    .type scal, @function
scal:
    # Broadcast a to four double-precision lanes.
    vbroadcastsd %xmm0, %ymm1

    # Process eight elements per iteration.
    movq %rdi, %rcx
    shrq $3, %rcx
    jz .Lcheck_four

    .p2align 4
.Lloop_eight:
    vmovupd  (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm2,  (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq $64, %rsi
    decq %rcx
    jnz .Lloop_eight

.Lcheck_four:
    testq $4, %rdi
    jz .Lcheck_two
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi

.Lcheck_two:
    testq $2, %rdi
    jz .Lcheck_one
    vmovupd (%rsi), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%rsi)
    addq $16, %rsi

.Lcheck_one:
    testq $1, %rdi
    jz .Ldone
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
