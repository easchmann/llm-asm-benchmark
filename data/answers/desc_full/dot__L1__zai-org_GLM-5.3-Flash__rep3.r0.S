# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
# Uses AVX (256-bit) vectorization with scalar cleanup. No FMA, no AVX-512.

    .text
    .globl dot
    .type dot, @function
dot:
    # s = 0 (zeroing with VEX encoding also clears upper bits of ymm0)
    vxorpd  %xmm0, %xmm0, %xmm0

    # Process 4 doubles per iteration while n >= 4
    cmp     $4, %rdi
    jl      .Lscalar

.Lvector:
    vmovupd (%rsi), %ymm1          # load 4 doubles from x (unaligned OK)
    vmovupd (%rdx), %ymm2          # load 4 doubles from y (unaligned OK)
    vmulpd  %ymm2, %ymm1, %ymm1    # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate into s
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .Lvector

.Lscalar:
    # Handle remaining 0..3 elements one at a time
    test    %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          # x[i]
    vmulsd  (%rdx), %xmm1, %xmm1   # x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0    # s += prod
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
