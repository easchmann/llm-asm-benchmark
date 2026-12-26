.text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x

    # Broadcast scalar 'a' to all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Check if n < 4
    cmpq    $3, %rdi
    jle     .L_scalar_loop

.L_vector_loop:
    # Process 4 doubles (32 bytes) per iteration
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_vector_loop

    # Handle remainder (0-3 elements)
    testq   %rdi, %rdi
    je      .L_exit

.L_scalar_loop:
    # Process remaining elements one by one using xmm registers
    # xmm0 still holds 'a'
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rdi
    jne     .L_scalar_loop

.L_exit:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size scal, .-scal
