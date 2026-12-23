# void scal(long n, double a, double *x)
# x[i] <- a * x[i] for i in [0, n)
#
# System V AMD64 calling convention:
#   n -> rdi
#   a -> xmm0
#   x -> rsi
#
# Uses AVX (256-bit) for the bulk of the array, scalar doubles for the tail.
# Unaligned 256-bit loads/stores are used, so no alignment assumption on x.

    .text
    .globl scal
    .type  scal, @function
scal:
    # Save the scalar multiplier (xmm0 gets clobbered in the vector loop).
    vmovapd %xmm0, %xmm3

    # Broadcast a into all lanes of ymm1.
    vbroadcastsd %xmm0, %ymm1

    # Loop counter.
    movq    %rdi, %rcx

    # Main loop: process 4 doubles per iteration.
.Lvector_loop:
    cmpq    $4, %rcx
    jb      .Ltail
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lvector_loop

    # Tail loop: process remaining 1-3 doubles one at a time.
.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone
.Lscalar_loop:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    # Zero the upper half of ymm0/ymm1 to avoid AVX-SSE transition penalties.
    vzeroupper
    ret

    .size scal, .-scal
