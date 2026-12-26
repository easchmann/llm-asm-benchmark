.text
.globl scal
.type scal, @function
.align 16
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)
    # Broadcast scalar 'a' to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    testq %rdi, %rdi
    jle .L_return

    # Process 4 elements per iteration (256-bit = 4 x double)
    movq %rdi, %rax
    shrq $2, %rax          # rax = n / 4
    je .L_scalar_loop      # If n < 4, skip vector loop

.L_vector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi         # Advance pointer by 4 doubles (32 bytes)
    decq %rax
    jne .L_vector_loop

    # Handle remainder elements (n % 4)
    andq $3, %rdi
    je .L_return

.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jne .L_scalar_loop

.L_return:
    vzeroupper
    ret

.size scal, .-scal
