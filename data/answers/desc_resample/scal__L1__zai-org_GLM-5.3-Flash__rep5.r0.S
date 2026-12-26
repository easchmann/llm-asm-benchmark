# void scal(long n, double a, double *x)
#   x[i] = a * x[i]  for i = 0 .. n-1
#
# System V AMD64 calling convention:
#   rdi = n   (at least 1)
#   xmm0 = a
#   rsi = x
#
# Uses AVX (128/256-bit FP64). No AVX-512. No external calls.

    .text
    .globl scal
    .type  scal, @function

scal:
    # Broadcast the scalar multiplier into all 4 lanes of ymm0.
    # (AVX: vmovddup from an xmm register replicates the low double.)
    vmovddup %xmm0, %ymm0

    movq %rdi, %rdx                 # rdx = remaining element count

.Lvec_loop:
    cmpq $4, %rdx                   # at least 4 elements left?
    jb   .Ltail                     # no -> handle remaining elements scalar

    # Vector body: 4 doubles (32 bytes) per iteration.
    vmulpd  (%rsi), %ymm0, %ymm1    # ymm1 = a * x[i..i+3]
    vmovupd %ymm1, (%rsi)           # store back in place
    addq    $32, %rsi               # advance pointer by 4 doubles
    subq    $4, %rdx                # n -= 4
    jmp     .Lvec_loop

.Ltail:
    testq %rdx, %rdx                # 0..3 elements left (may be 0)
    je    .Ldone

.Lscal_loop:
    vmulsd  (%rsi), %xmm0, %xmm1    # xmm1 = a * x[i]
    vmovsd  %xmm1, (%rsi)           # store back in place
    addq    $8, %rsi                # next double
    decq    %rdx
    jne     .Lscal_loop

.Ldone:
    vzeroupper                      # avoid AVX <-> SSE transition penalties
    ret

    .size scal, .-scal
