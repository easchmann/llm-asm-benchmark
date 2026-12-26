# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], i = 0 .. n-1

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Incoming: rdi = n, xmm0 = a, rsi = x, rdx = y
    # All registers used (rax, rcx, rsi, rdi, rdx, xmm0) are caller-saved.

    # rcx = n & 3  (remainder count)
    movq    %rdi, %rcx
    andq    $3, %rcx

    # rax = n >> 2  (number of 4-element blocks)
    movq    %rdi, %rax
    sarq    $2, %rax

    # ymm0 = a broadcast to all 4 lanes
    vbroadcastsd %xmm0, %ymm0

    # ---- main vector loop: process 4 doubles per iteration ----
    testq   %rax, %rax
    je      .Lscalar
.Lvec_loop:
    vmovupd (%rsi), %ymm1          # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # a * x[i..i+3]
    vaddpd  (%rdx), %ymm1, %ymm1   # + y[i..i+3]
    vmovupd %ymm1, (%rdx)          # store result to y[i..i+3]
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvec_loop

    # ---- scalar remainder loop: process 1 double per iteration ----
.Lscalar:
    testq   %rcx, %rcx
    je      .Ldone
.Lscl_loop:
    movsd   (%rsi), %xmm1          # x[i]
    mulsd   %xmm0, %xmm1           # a * x[i]
    addsd   (%rdx), %xmm1          # + y[i]
    movsd   %xmm1, (%rdx)          # y[i] = result
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscl_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
