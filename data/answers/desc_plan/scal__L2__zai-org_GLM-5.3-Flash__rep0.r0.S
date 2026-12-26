# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n in RDI, a in XMM0 (low 64 bits), x in RSI
# Uses AVX (256-bit) for the main loop, SSE2 scalar ops for the remainder.

    .text
    .globl scal
    .type  scal, @function
scal:
    # RAX = n >> 2   (number of full 4-element groups)
    # RDX = n & 3    (number of leftover elements)
    movq   %rdi, %rax
    movq   %rdi, %rdx
    shrq   $2, %rax
    andq   $3, %rdx

    # YMM0 = broadcast of a (XMM0 low 64 bits remain a, untouched)
    vbroadcastsd %xmm0, %ymm0

    .p2align 4
.Lvector_loop:
    testq  %rax, %rax          # skip main loop if fewer than 4 elements
    jz     .Lremainder_check
.Lvector_body:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq   $32, %rsi
    decq   %rax
    jnz    .Lvector_body

.Lremainder_check:
    testq  %rdx, %rdx          # skip remainder loop if n was a multiple of 4
    jz     .Ldone

    # XMM3 keeps a copy of the scalar multiplier (safety; XMM0 low half
    # still holds a, but using a dedicated copy is cleanest)
    vmovapd %xmm0, %xmm3
.Lscalar_body:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq   $8, %rsi
    decq   %rdx
    jnz    .Lscalar_body

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
