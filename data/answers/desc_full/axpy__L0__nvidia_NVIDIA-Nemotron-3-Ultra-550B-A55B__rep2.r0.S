.section .text
.globl axpy
.type axpy, @function
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # Args:
    #   %rdi = n
    #   %xmm0 = a
    #   %rdx = x
    #   %rcx = y

    mov     %rdi, %rax        # Copy n to rax
    shr     $2, %rax          # rax = n / 4 (vector loop count)
    jz      .Lscalar          # If n < 4, skip vector loop

    vbroadcastsd %xmm0, %ymm0 # Broadcast scalar 'a' to all 4 lanes of ymm0

.Lvector_loop:
    vmovupd (%rdx), %ymm1     # Load 4 doubles from x (unaligned)
    vmovupd (%rcx), %ymm2     # Load 4 doubles from y (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # ymm1 = a * x
    vaddpd  %ymm1, %ymm2, %ymm2 # ymm2 = y + a*x
    vmovupd %ymm2, (%rcx)     # Store 4 doubles to y (unaligned)

    add     $32, %rdx         # Advance x pointer by 4*8 bytes
    add     $32, %rcx         # Advance y pointer by 4*8 bytes
    dec     %rax
    jnz     .Lvector_loop

.Lscalar:
    and     $3, %rdi          # rdi = n % 4 (remaining elements)
    jz      .Lend

.Lscalar_loop:
    movsd   (%rdx), %xmm1     # Load x[i]
    mulsd   %xmm0, %xmm1      # xmm1 = a * x[i]
    addsd   (%rcx), %xmm1     # xmm1 += y[i]
    movsd   %xmm1, (%rcx)     # Store y[i]

    add     $8, %rdx
    add     $8, %rcx
    dec     %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                # Clear upper YMM state for SSE compatibility
    ret
.size axpy, .-axpy
