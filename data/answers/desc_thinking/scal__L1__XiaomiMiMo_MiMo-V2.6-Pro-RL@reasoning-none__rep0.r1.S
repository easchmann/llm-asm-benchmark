    .text
    .globl scal
    .type scal, @function
scal:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Broadcast 'a' into all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rcx        # rcx = loop counter (n)
    cmpq $4, %rdi
    jl .L_scalar_loop

.L_vector_loop:
    vmovupd (%rsi), %ymm1  # load 4 doubles from x
    vmulpd %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rsi)  # store back to x
    addq $32, %rsi         # advance pointer by 4 doubles
    subq $4, %rcx          # decrement counter
    cmpq $4, %rcx
    jge .L_vector_loop

    testq %rcx, %rcx
    jz .L_done

.L_scalar_loop:
    vmovsd (%rsi), %xmm1   # load scalar double
    vmulsd %xmm0, %xmm1, %xmm1  # multiply by a
    vmovsd %xmm1, (%rsi)   # store back
    addq $8, %rsi          # advance pointer by 1 double
    decq %rcx
    jnz .L_scalar_loop

.L_done:
    vzeroupper
    ret
