# void axpy(long n, double a, const double *x, double *y)
# Computes: y[i] = a * x[i] + y[i] for i in [0, n)
#
# System V AMD64 calling convention:
#   n  -> rdi     (long)
#   a  -> xmm0    (double)
#   x  -> rsi     (const double *)
#   y  -> rdx     (double *)
#
# Uses AVX: 4 doubles per iteration (256-bit), scalar fallback for remainder.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Broadcast scalar a across all lanes of ymm0
    vmovddup %xmm0, %ymm0            # ymm0 = { a, a, a, a }

.Lvector_loop:
    cmpq    $4, %rdi                 # more than 3 elements left?
    jl      .Lremainder

    # ymm1 = a * x[0..3]
    vmulpd  (%rsi), %ymm0, %ymm1
    # ymm1 = ymm1 + y[0..3]
    vaddpd  (%rdx), %ymm1, %ymm1
    # store result back
    vmovapd %ymm1, (%rdx)

    addq    $32, %rsi                # advance x by 4 doubles
    addq    $32, %rdx                # advance y by 4 doubles
    subq    $4, %rdi                 # n -= 4
    jmp     .Lvector_loop

.Lremainder:
    testq   %rdi, %rdi
    jle     .Ldone

.Lscalar_loop:
    # xmm1 = a * x[i]
    vmulsd  (%rsi), %xmm0, %xmm1
    # xmm1 = xmm1 + y[i]
    vaddsd  (%rdx), %xmm1, %xmm1
    # store result back
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rsi                 # advance x by 1 double
    addq    $8, %rdx                 # advance y by 1 double
    decq    %rdi                     # n -= 1
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                       # clear upper YMM bits before returning
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
