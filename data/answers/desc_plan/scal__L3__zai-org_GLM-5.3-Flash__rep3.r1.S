# void scal(long n, double a, double *x)
# Multiply every element of x[0..n-1] by a, in place.
# System V AMD64: n in RDI, a in XMM0, x in RSI.
# Uses AVX (256-bit vmulpd) for the main loop, scalar math for the tail.

    .text
    .globl  scal
    .type   scal, @function
scal:
    # rcx = n / 4   (number of full 4-double vectors)
    mov     %rdi, %rcx
    shr     $2, %rcx

    # rdx = n mod 4 (remainder elements, 0..3)
    mov     %rdi, %rdx
    and     $3, %rdx

    # ymm0 = {a, a, a, a}
    # Note: the register-source form of vmovddup only exists for XMM destinations,
    # so instead use vbroadcastsd (AVX2 register-source form), which is permitted.
    vbroadcastsd %xmm0, %ymm0

.Ltail_prep:
    test    %rcx, %rcx
    jz      .Ltail_check

.Lvector:
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lvector

.Ltail_check:
    test    %rdx, %rdx
    jz      .Ldone

.Ltail:
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rdx
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
