    .text
    .globl  axpy
    .type   axpy, @function
# void axpy(long n, double a, const double *x, double *y)
#   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
# Computes y[i] = a * x[i] + y[i] for i in [0, n).
axpy:
    vbroadcastsd %xmm0, %ymm1       # %ymm1 = {a, a, a, a} (AVX2 reg-source broadcast)

    xorl    %eax, %eax              # %rax = i = 0 (element index)
    leaq    -4(%rdi), %rcx          # %rcx = n - 4 (main-loop bound; negative if n < 4)

# Main loop: 4 doubles (32 bytes) per iteration; runs while i <= n - 4.
.Lloop4:
    cmpq    %rcx, %rax              # signed i vs n - 4
    jg      .Ltail                  # if i > n - 4, fewer than 4 elements remain
    vmovupd (%rsi,%rax,8), %ymm2    # load x[i .. i+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # a * x[i .. i+3]
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2   # + y[i .. i+3] (unaligned mem operand OK)
    vmovupd %ymm2, (%rdx,%rax,8)    # store y[i .. i+3]
    addq    $4, %rax                # i += 4
    jmp     .Lloop4

# Scalar tail: handles the remaining n mod 4 elements (0 to 3 of them).
.Ltail:
    cmpq    %rdi, %rax              # signed i vs n
    jge     .Ldone                  # if i >= n, finished
    vmovsd  (%rsi,%rax,8), %xmm2    # load x[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # a * x[i] (scalar a)
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2   # + y[i]
    vmovsd  %xmm2, (%rdx,%rax,8)    # store y[i]
    incq    %rax                    # i += 1
    jmp     .Ltail

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalty for caller
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
