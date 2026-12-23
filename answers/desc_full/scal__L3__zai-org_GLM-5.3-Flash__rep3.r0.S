# void scal(long n, double a, double *x)
# Multiplies every element of x[0..n-1] by a, in place.
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl scal
scal:
    # Broadcast the scalar a into all lanes of a YMM register (AVX2).
    vbroadcastsd    %xmm0, %ymm0

    # rcx = number of remaining elements
    movq            %rdi, %rcx

.align 16
.loop8:
    cmpq            $8, %rcx
    jb              .tail               # fewer than 8 elements left -> scalar tail

    # Process 8 doubles (two 32-byte vectors) per iteration.
    vmulpd          (%rsi), %ymm0, %ymm1
    vmulpd          32(%rsi), %ymm0, %ymm2
    vmovupd         %ymm1, (%rsi)
    vmovupd         %ymm2, 32(%rsi)

    addq            $64, %rsi
    subq            $8, %rcx
    jmp             .loop8

.align 16
.tail:
    testq           %rcx, %rcx
    je              .done               # nothing left to do

.scalar_tail:
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1 # xmm1 = xmm1 * a
    vmovsd          %xmm1, (%rsi)

    addq            $8, %rsi
    decq            %rcx
    jne             .scalar_tail

.done:
    vzeroupper
    ret
