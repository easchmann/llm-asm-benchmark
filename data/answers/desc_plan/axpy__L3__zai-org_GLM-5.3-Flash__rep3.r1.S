# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], for i in [0, n)
#
# AT&T syntax, x86-64 System V, GNU assembler.
# Uses AVX (no AVX-512); main loop processes 4 doubles per iteration with
# vmulpd/vaddpd (no FMA3 assumption), tail handled scalar, 1 double/iter.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    mov       %rdi, %rax           # rax = elements remaining

    # Broadcast scalar a into all 4 lanes of ymm0, using only AVX1
    # instructions (the register-form vbroadcastsd ymm, xmm is AVX2 and
    # not universally accepted by assemblers/CPUs here).
    vmovddup  %xmm0, %xmm1         # xmm1 = { a, a }
    vinsertf128 $0x1, %xmm1, %ymm1, %ymm0   # ymm0 = { a, a, a, a }

    # main loop: 4 doubles per iteration while rax >= 4
.Lvec:
    cmp     $4, %rax
    jb      .Ltail
    vmovupd (%rsi), %ymm1          # x[k..k+3] (unaligned load is safe)
    vmovupd (%rdx), %ymm2          # y[k..k+3]
    vmulpd  %ymm0, %ymm1, %ymm3    # a * x[k..k+3]
    vaddpd  %ymm2, %ymm3, %ymm3    # + y[k..k+3]
    vmovupd %ymm3, (%rdx)          # store back into y
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rax
    jne     .Lvec

.Ltail:
    # scalar: 1 double per iteration while rax > 0 (handles n mod 4)
    test    %rax, %rax
    je      .Ldone
.Lscalar:
    vmulsd  (%rsi), %xmm0, %xmm3   # a * x[i]
    vaddsd  (%rdx), %xmm3, %xmm3   # + y[i]
    vmovsd  %xmm3, (%rdx)          # store back into y
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
