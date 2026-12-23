# void scal(long n, double a, double *x)
#   x[i] *= a for i in [0, n)
#
# System V AMD64: n -> RDI, a -> XMM0 (low double), x -> RSI
# Uses AVX (256-bit) for the main loop, scalar double ops for the tail.
# No callee-saved registers are touched, so no prologue/epilogue needed.

    .text
    .globl scal
    .type  scal, @function
scal:
    # Compute remainder = n & 3, blocks = n >> 2.
    movq    %rdi, %rax          # RAX = n
    andq    $3, %rax            # RAX = remainder (0..3)
    shrq    $2, %rdi            # RDI = number of full 4-double blocks

    # Broadcast scalar a into all lanes of YMM1 (low lane of XMM0 holds a).
    vbroadcastsd %xmm0, %ymm1

.Lvec_loop:
    testq   %rdi, %rdi
    jz      .Ltail_prep
    vmovupd (%rsi), %ymm0       # load 4 doubles (unaligned-safe)
    vmulpd  %ymm1, %ymm0, %ymm0 # multiply by broadcast a
    vmovupd %ymm0, (%rsi)       # store back in place
    addq    $32, %rsi
    decq    %rdi
    jnz     .Lvec_loop

.Ltail_prep:
    # Handle the remaining (n & 3) elements one at a time.
    movq    %rax, %rdi          # RDI = remainder count
.Ltail_loop:
    testq   %rdi, %rdi
    jz      .Ldone
    vmovsd  (%rsi), %xmm0       # load one double
    vmulsd  %xmm1, %xmm0, %xmm0 # multiply (low lane of YMM1 holds a)
    vmovsd  %xmm0, (%rsi)       # store back
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    ret
    .size scal, .-scal
