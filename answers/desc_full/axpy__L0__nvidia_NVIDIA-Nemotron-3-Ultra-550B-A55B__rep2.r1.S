.section .text
.globl axpy
.type axpy, @function
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V AMD64 calling convention:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #   %rdx = y

    mov     %rdi, %rax        # Copy n to rax for vector loop count
    shr     $2, %rax          # rax = n / 4 (each YMM register holds 4 doubles)
    jz      .Lscalar          # If n < 4, skip vector loop

    vbroadcastsd %xmm0, %ymm0 # Broadcast scalar 'a' to all 4 lanes of ymm0

.Lvector_loop:
    vmovupd (%rsi), %ymm1     # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2     # Load 4 doubles from y (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # ymm1 = a * x
    vaddpd  %ymm1, %ymm2, %ymm2 # ymm2 = y + a*x
    vmovupd %ymm2, (%rdx)     # Store 4 doubles to y (unaligned)

    add     $32, %rsi         # Advance x pointer by 4*8 bytes
    add     $32, %rdx         # Advance y pointer by 4*8 bytes
    dec     %rax
    jnz     .Lvector_loop

.Lscalar:
    and     $3, %rdi          # rdi = n % 4 (remaining elements)
    jz      .Lend

.Lscalar_loop:
    movsd   (%rsi), %xmm1     # Load x[i]
    mulsd   %xmm0, %xmm1      # xmm1 = a * x[i]
    addsd   (%rdx), %xmm1     # xmm1 += y[i]
    movsd   %xmm1, (%rdx)     # Store y[i]

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                # Clear upper YMM state for SSE compatibility
    ret
.size axpy, .-axpy
