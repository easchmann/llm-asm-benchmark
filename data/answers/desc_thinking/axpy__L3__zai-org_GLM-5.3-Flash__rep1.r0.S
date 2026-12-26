# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], for i in [0, n)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a (double, in low 64 bits)
#   rsi = x
#   rdx = y

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast the scalar a to all lanes of an xmm register.
    vbroadcastsd %xmm0, %xmm0

    # rcx = number of full 4-double (16-byte) blocks.
    movq    %rdi, %rcx
    shrq    $2, %rcx
    jrcxz   .Ltail              # fewer than 4 elements: go straight to tail

.Lvec:
    vmovupd (%rsi), %xmm1       # load 2 doubles of x (unaligned)
    vmulpd  %xmm0, %xmm1, %xmm1 # a * x
    vaddpd  (%rdx), %xmm1, %xmm1# add y (unaligned)
    vmovupd %xmm1, (%rdx)       # store back to y
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $1, %rcx
    jne     .Lvec

.Ltail:
    # rax = n & 3 : remaining elements handled one at a time.
    movq    %rdi, %rax
    andq    $3, %rax
    jrcxz   .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm1       # load double from x
    vmulsd  %xmm0, %xmm1, %xmm1 # a * x
    vaddsd  (%rdx), %xmm1, %xmm1# add y
    vmovsd  %xmm1, (%rdx)       # store back to y
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rax
    jne     .Ltail_loop

.Ldone:
    ret
    .size axpy, .-axpy
