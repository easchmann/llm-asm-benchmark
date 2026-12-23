# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], i = 0..n-1
#
# System V: n = rdi, a = xmm0, x = rsi, y = rdx
# rcx = element index i
# rax = n & -4  (end of the 4-wide vector part)
# ymm0 = a broadcast to all lanes (low lane still holds a, used by scalar tail)
# ymm1 = temporary (loaded data), xmm1 = scalar temporary

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # Broadcast the scalar a to all four lanes of ymm0.
    vbroadcastsd    %xmm0, %ymm0

    # rax = n & -4 : index one past the last full 4-element block.
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = i = 0
    xorq    %rcx, %rcx

    # ---------- vector loop: while (i < (n & -4)) ----------
    cmpq    %rax, %rcx
    jae     .Lscalar
.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1        # x[i..i+3]  (unaligned ok)
    vmulpd  %ymm0, %ymm1, %ymm1         # a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 # + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)        # y[i..i+3] = result
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec_loop

    # ---------- scalar tail: while (i < n) ----------
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1        # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1         # a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)        # y[i] = result
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   axpy, . - axpy
    .section .note.GNU-stack,"",@progbits
