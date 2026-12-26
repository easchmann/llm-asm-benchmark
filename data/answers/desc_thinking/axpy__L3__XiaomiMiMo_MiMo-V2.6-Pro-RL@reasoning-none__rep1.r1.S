    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    subq $8, %rsp
    movsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm1     # ymm1 = [a, a, a, a]
    addq $8, %rsp

    movq %rdi, %rax
    movq %rsi, %rdi
    movq %rdx, %rsi

.L_block4:
    cmpq $4, %rax
    jl .L_scalar

    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)

    addq $32, %rdi
    addq $32, %rsi
    subq $4, %rax
    jmp .L_block4

.L_scalar:
    testq %rax, %rax
    jle .L_done

.L_scalar_loop:
    movsd (%rdi), %xmm2
    movsd (%rsi), %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rsi)

    addq $8, %rdi
    addq $8, %rsi
    decq %rax
    jnz .L_scalar_loop

.L_done:
    vzeroupper
    ret
