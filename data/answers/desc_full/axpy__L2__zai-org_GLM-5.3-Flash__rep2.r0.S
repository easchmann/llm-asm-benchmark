# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]  for i in [0, n)
#
# System V AMD64 calling convention:
#   rdi = n        (long)
#   xmm0 = a       (double)
#   rsi = x        (const double *)
#   rdx = y        (double *)
#
# Uses AVX (no AVX-512, no AVX2 needed here).
# Main loop processes 4 doubles per iteration with YMM registers.
# Remainder (n % 4) is handled scalar, one double at a time.

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    # Broadcast scalar a into all 4 lanes of ymm0.
    # vmovddup with an xmm register operand is AVX (not AVX2):
    # duplicates the low 64 bits into each 64-bit lane.
    vmovddup    %xmm0, %ymm0

.Lloop4:
    cmpq    $4, %rdi            # while (n >= 4)
    jb      .Ltail

    vmovupd (%rsi), %ymm1       # ymm1 = x[i..i+3]        (unaligned load ok)
    vmulpd  %ymm0, %ymm1, %ymm1 # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx), %ymm1, %ymm1# ymm1 = a*x[i..i+3] + y[i..i+3]
    vmovupd %ymm1, (%rdx)       # store back to y

    addq    $32, %rsi           # advance x by 4 doubles
    addq    $32, %rdx           # advance y by 4 doubles
    subq    $4, %rdi            # n -= 4
    jmp     .Lloop4

.Ltail:
    testq   %rdi, %rdi          # while (n > 0)
    je      .Ldone

    vmovsd  (%rsi), %xmm1       # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1 # xmm1 = a * x[i]
    vaddsd  (%rdx), %xmm1, %xmm1# xmm1 = a*x[i] + y[i]
    vmovsd  %xmm1, (%rdx)       # y[i] = result

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Ltail

.Ldone:
    vzeroupper                  # clear upper YMM bits before returning
    ret                         # to avoid SSE/AVX transition penalties

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
