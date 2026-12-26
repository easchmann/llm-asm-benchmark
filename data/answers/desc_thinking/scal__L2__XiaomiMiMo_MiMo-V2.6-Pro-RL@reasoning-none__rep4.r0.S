    .globl scal
    .type scal, @function
    .text

scal:
    movq %rdi, %rcx          // copy n into rcx (loop counter)
    // rdi = n, xmm0 = a, rsi = x

    // Broadcast a into ymm1 for AVX path
    vbroadcastsd %xmm0, %ymm1

    movq %rcx, %rdx
    shrq $2, %rdx            // rdx = n / 4
    jz .scalar_loop

.avx_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rdx
    jnz .avx_loop

    // remainder = n % 4
    andq $3, %rcx
    jz .done

.scalar_loop:
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz .scalar_loop

.done:
    vzeroupper
    ret

    .size scal, .-scal
