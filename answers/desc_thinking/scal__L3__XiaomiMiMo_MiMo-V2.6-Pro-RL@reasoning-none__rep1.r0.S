    .globl scal
    .type scal, @function
scal:
    # Arguments: n in %rdi, a in %xmm0, x in %rsi
    # n >= 1

    # Load a into a ymm register to broadcast (for both scalar and vector use)
    vbroadcastsd %xmm0, %ymm2

    # Initialize loop index counter
    xorq %rcx, %rcx

    # Check if we can do 4-element AVX steps
    movq %rdi, %rax
    shrq $2, %rax       # rax = n / 4
    jz .remainder       # if < 4 elements, skip vector loop

.vector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %rcx, 8)
    addq $4, %rcx
    cmpq %rcx, %rdi
    jge .vector_loop

.remainder:
    cmpq %rcx, %rdi
    je .done

.scalar_loop:
    vmovsd (%rsi, %rcx, 8), %xmm0
    vmulsd %xmm0, %xmm2, %xmm0
    vmovsd %xmm0, (%rsi, %rcx, 8)
    addq $1, %rcx
    cmpq %rcx, %rdi
    jge .scalar_loop

.done:
    vzeroupper
    ret
