# void scal(long n, double a, double *x)
# Multiply every element of x[0..n-1] by a, in place.
#
# System V AMD64 calling convention:
#   n (long)    -> RDI
#   a (double)  -> XMM0
#   x (double*) -> RSI
#
# Main loop: AVX, 4 doubles (32 bytes) per iteration, unaligned loads/stores.
# Tail loop: scalar SSE2 (MOVSD/MULSD), handles n mod 4 remaining elements.
# No callee-saved registers are touched; no stack use.

    .text
    .globl scal
scal:
    # XMM0 = broadcast of a into all four double lanes (AVX).
    vbroadcastsd %xmm0, %ymm0

.Lvector_loop:
    cmpq    $4, %rdi            # while remaining >= 4
    jb      .Ltail

    vmovupd (%rsi), %ymm1       # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by broadcast(a)
    vmovupd %ymm1, (%rsi)       # store back (unaligned)

    addq    $32, %rsi           # advance pointer by 4 doubles
    subq    $4, %rdi            # remaining -= 4
    jmp     .Lvector_loop

.Ltail:
    testq   %rdi, %rdi          # 0..3 elements left
    jz      .Ldone

    movsd   (%rsi), %xmm1       # load one double
    mulsd   %xmm0, %xmm1        # multiply by a (low lane of XMM0)
    movsd   %xmm1, (%rsi)       # store back

    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail

.Ldone:
    ret
