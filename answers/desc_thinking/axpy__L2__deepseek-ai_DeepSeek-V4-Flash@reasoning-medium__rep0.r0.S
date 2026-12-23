# axpy: y = a * x + y
# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 calling convention, AT&T syntax

.text
.globl axpy
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Compute vector count (n / 4) and remainder (n % 4)
    mov     %rdi, %r8           # r8 = n
    shr     $2, %r8             # r8 = n / 4
    mov     %rdi, %r9
    and     $3, %r9             # r9 = n % 4

    # Broadcast scalar a into all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # If no full vector tiles, skip to remainder
    test    %r8, %r8
    jz      .Lremainder

    # Process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # load 4 x[i]
    vmulpd  %ymm0, %ymm1, %ymm1 # x[i] * a
    vmovupd (%rdx), %ymm2       # load 4 y[i]
    vaddpd  %ymm2, %ymm1, %ymm1 # y[i] + a * x[i]
    vmovupd %ymm1, (%rdx)       # store result
    add     $32, %rsi           # advance x by 4 doubles
    add     $32, %rdx           # advance y by 4 doubles
    dec     %r8
    jnz     .Lvector_loop

    # Handle remaining 0–3 elements with scalar operations
.Lremainder:
    test    %r9, %r9
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1       # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1 # a * x[i]
    vmovsd  (%rdx), %xmm2       # load y[i]
    vaddsd  %xmm2, %xmm1, %xmm1 # y[i] + a * x[i]
    vmovsd  %xmm1, (%rdx)       # store result
    add     $8, %rsi            # advance x by 1 double
    add     $8, %rdx            # advance y by 1 double
    dec     %r9
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                  # avoid SSE/AVX transition penalty
    ret
