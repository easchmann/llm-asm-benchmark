.section .text
.globl axpy
.type axpy, @function
axpy:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double*)
    # RDX = y (double*)

    # Broadcast scalar a to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop count = n / 4
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    je .Lremainder

.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    # ymm1 = x * a
    vmulpd %ymm0, %ymm1, %ymm1
    # ymm2 = y + x*a
    vaddpd %ymm1, %ymm2, %ymm2

    # Store result to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    add $32, %rsi
    add $32, %rdx

    dec %rcx
    jne .Lvector_loop

.Lremainder:
    # Remainder = n % 4
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    je .Lreturn

    # Scalar cleanup (AVX scalar ops on XMM registers)
    # XMM0 still holds a in low lane
.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2

    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2

    vmovsd %xmm2, (%rdx)

    add $8, %rsi
    add $8, %rdx

    dec %rax
    jne .Lscalar_loop

.Lreturn:
    ret

.size axpy, .-axpy
