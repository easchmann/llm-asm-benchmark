# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return -> xmm0
# Uses AVX (256-bit) with vmovupd so any alignment is handled,
# plus a scalar tail for the remaining n % 4 elements.

    .text
    .globl dot
    .type  dot, @function
dot:
    # zero the vector accumulator (all 256 bits)
    vpxor   %xmm0, %xmm0, %xmm0

    # main loop: process 4 doubles per iteration
    cmp     $4, %rdi
    jl      .Ltail
.Lloop:
    vmovupd (%rsi), %ymm1          # x[i..i+3]
    vmovupd (%rdx), %ymm2          # y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1    # x[i..]*y[i..]
    vaddpd  %ymm1, %ymm0, %ymm0    # s += ...
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .Lloop

.Ltail:
    # scalar loop for remaining 0..3 elements
    test    %rdi, %rdi
    je      .Ldone
.Lscalar:
    vmovsd  (%rsi), %xmm1          # x[i]
    vmulsd  (%rdx), %xmm1, %xmm1   # x[i]*y[i]
    vaddsd  %xmm1, %xmm0, %xmm0    # s += ...
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size  dot, .-dot
