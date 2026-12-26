.section .text
.globl scal
.type scal, @function
.align 16
scal:
    # void scal(long n, double a, double *x)
    # RDI = n, XMM0 = a, RSI = x
    testq   %rdi, %rdi
    jle     .Lend                 # n <= 0 (should not happen per spec, but safe)

    # Broadcast scalar 'a' to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized loop: process 4 doubles per iteration (AVX2, 256-bit)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # RCX = n / 4
    jz      .Lremainder           # Skip vector loop if n < 4

.Lvec_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # Multiply by a
    vmovupd %ymm1, (%rsi)         # Store 4 doubles
    addq    $32, %rsi             # Advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvec_loop

.Lremainder:
    # Handle remaining 0-3 elements with scalar SSE2
    andq    $3, %rdi              # RDI = n % 4
    jz      .Lend

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1         # Load one double
    vmulsd  %xmm0, %xmm1, %xmm1   # Multiply by a (low 64 bits of XMM0)
    vmovsd  %xmm1, (%rsi)         # Store one double
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                    # Avoid AVX-SSE transition penalty
    ret

.size scal, .-scal
