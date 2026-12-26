# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], for i in [0, n)
#
# AT&T syntax, x86-64 System V, GNU assembler.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd ymm0, xmm0        # replicate scalar a into all 4 lanes
    mov       %rdi, %rax           # rax = elements remaining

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
