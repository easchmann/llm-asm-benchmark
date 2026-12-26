# scal(long n, double a, double *x)
# for (long i = 0; i < n; i++) x[i] = a * x[i];
#
# System V AMD64: n in RDI, a in XMM0, x in RSI.
# Uses AVX for the 4-wide main loop, scalar double ops for the tail.

    .text
    .globl scal
scal:
    # Save a copy of the scalar multiplier for the tail loop.
    vmovsd   %xmm0, %xmm1, %xmm1        # xmm1 = a

    # Broadcast a into all four lanes of YMM0.
    vbroadcastsd %xmm0, %ymm0           # ymm0 = {a, a, a, a}

    # ---- Vector main loop: 4 doubles per iteration ----
.Lvec:
    cmpq     $4, %rdi
    jl       .Ltail
    vmovupd  (%rsi), %ymm2              # load x[i..i+3]
    vmulpd   %ymm0, %ymm2, %ymm2        # multiply by a
    vmovupd  %ymm2, (%rsi)              # store back in place
    addq     $32, %rsi                  # advance 4 elements
    subq     $4, %rdi
    jmp      .Lvec

    # ---- Scalar tail loop: remaining 1-3 doubles ----
.Ltail:
    testq    %rdi, %rdi
    jz       .Ldone
.Ltail_loop:
    vmovsd   (%rsi), %xmm2              # load x[i]
    vmulsd   %xmm1, %xmm2, %xmm2        # multiply by a
    vmovsd   %xmm2, (%rsi)              # store back
    addq     $8, %rsi                   # advance 1 element
    decq     %rdi
    jnz      .Ltail_loop

.Ldone:
    vzeroupper
    ret
