# void axpy(long n, double a, const double *x, double *y)
# y[i] <- a * x[i] + y[i] for i in [0, n)
#
# System V AMD64: n in RDI, a in XMM0, x in RSI, y in RDX.
# Uses AVX (256-bit) for the main loop, scalar SSE2 ops for the remainder.
# Only volatile registers are used; no stack frame needed.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Broadcast a into all 4 lanes of YMM0 (low lane of XMM0 still holds a).
    vbroadcastsd    %xmm0, %ymm0

    # RCX = remaining element count
    movq            %rdi, %rcx

.Lvector_loop:
    cmpq            $4, %rcx
    jl              .Lscalar_loop

    # ymm1 = x[0..3] * a
    vmovupd         (%rsi), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    # ymm2 = y[0..3] + ymm1
    vmovupd         (%rdx), %ymm2
    vaddpd          %ymm1, %ymm2, %ymm2
    vmovupd         %ymm2, (%rdx)

    addq            $32, %rsi
    addq            $32, %rdx
    subq            $4, %rcx
    jmp             .Lvector_loop

.Lscalar_loop:
    testq           %rcx, %rcx
    je              .Ldone

    # xmm1 = a * x[i]   (a is in the low lane of xmm0)
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    # y[i] = y[i] + a * x[i]
    vmovsd          (%rdx), %xmm2
    vaddsd          %xmm1, %xmm2, %xmm2
    vmovsd          %xmm2, (%rdx)

    addq            $8, %rsi
    addq            $8, %rdx
    subq            $1, %rcx
    jmp             .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
