.section .text
.globl axpy
.type axpy, @function
.align 16
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar 'a' to all lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration (256-bit / 64-bit = 4)
    mov %rdi, %rcx
    shr $2, %rcx                # rcx = n / 4
    jz .Lremainder              # Skip vector loop if n < 4

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1               # Load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1          # ymm1 = x * a
    vaddpd (%rdx), %ymm1, %ymm1         # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx)               # Store result to y[i..i+3]

    add $32, %rsi                       # Advance x pointer by 4*8 bytes
    add $32, %rdx                       # Advance y pointer by 4*8 bytes
    dec %rcx
    jnz .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements
    and $3, %rdi
    jz .Lend

    .p2align 4
.Lscalar_loop:
    movsd (%rsi), %xmm1         # Load x[i]
    mulsd %xmm0, %xmm1          # xmm1 *= a (low 64 bits of xmm0 hold 'a')
    addsd (%rdx), %xmm1         # xmm1 += y[i]
    movsd %xmm1, (%rdx)         # Store y[i]

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar_loop

.Lend:
    vzeroupper                  # Clear upper YMM state for ABI compliance
    ret

.size axpy, .-axpy
