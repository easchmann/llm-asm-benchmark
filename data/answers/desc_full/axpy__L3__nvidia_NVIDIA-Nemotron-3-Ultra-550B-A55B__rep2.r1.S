.section .text
.globl axpy
.type axpy, @function
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # RDI = n, XMM0 = a, RSI = x, RDX = y

    # Handle n <= 3 with scalar loop
    cmp $3, %rdi
    jbe .L_scalar_cleanup

    # Broadcast scalar 'a' to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Main vector loop: process 16 elements per iteration (4x YMM unroll)
    # RCX = iteration count (n / 16)
    mov %rdi, %rcx
    shr $4, %rcx
    jz .L_vec_4_setup

.L_vec_loop_16:
    # Iteration 1 (offset 0)
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    # Iteration 2 (offset 32 bytes / 4 doubles)
    vmovupd 32(%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd 32(%rdx), %ymm2, %ymm2
    vmovupd %ymm2, 32(%rdx)

    # Iteration 3 (offset 64 bytes)
    vmovupd 64(%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd 64(%rdx), %ymm2, %ymm2
    vmovupd %ymm2, 64(%rdx)

    # Iteration 4 (offset 96 bytes)
    vmovupd 96(%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd 96(%rdx), %ymm2, %ymm2
    vmovupd %ymm2, 96(%rdx)

    add $128, %rsi
    add $128, %rdx
    dec %rcx
    jnz .L_vec_loop_16

    # Fall through to 4-element loop setup

.L_vec_4_setup:
    # Process remaining multiples of 4 elements (0 to 12 elements)
    mov %rdi, %rcx
    and $15, %rcx
    shr $2, %rcx
    jz .L_scalar_cleanup

.L_vec_loop_4:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .L_vec_loop_4

.L_scalar_cleanup:
    # Process remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx
    jz .L_exit

.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar_loop

.L_exit:
    vzeroupper
    ret

.size axpy, .-axpy
