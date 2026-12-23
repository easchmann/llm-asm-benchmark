# void axpy(long n, double a, const double *x, double *y)
# y[i] <- a * x[i] + y[i]
# GNU assembler, AT&T syntax, System V x86-64
# Uses AVX for the main loop (4 doubles/iter), SSE2 for the scalar tail.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    movq    %rdi, %rcx              # rcx = remaining count

    # Broadcast a into all four lanes of ymm0 (AVX only, no FMA needed).
    vmovddup %xmm0, %xmm0           # xmm0 = [a, a]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [a, a, a, a]

    cmpq    $4, %rcx
    jb      .Ltail

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1     # + y[i..i+3]
    vmovupd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec_loop

.Ltail:
    testq   %rcx, %rcx
    je      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
