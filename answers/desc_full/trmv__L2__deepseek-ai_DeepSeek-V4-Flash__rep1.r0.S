    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    testq   %rdi, %rdi
    jle     .Ldone                  # if n <= 0, return

    xorl    %r8d, %r8d              # i = 0
.Louter:
    # y[i] = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    xorl    %r9d, %r9d              # j = 0
.Linner:
    cmpq    %r8, %r9                # if j > i, skip
    jg      .Lnextj

    # load L[i*n + j]
    movq    %r8, %rax
    imulq   %rdi, %rax              # rax = i*n
    addq    %r9, %rax               # rax = i*n + j
    vmovsd  (%rsi,%rax,8), %xmm1

    # load x[j]
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1     # multiply
    vaddsd  (%rcx,%r8,8), %xmm1, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

.Lnextj:
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Linner

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter

.Ldone:
    ret
    .size   trmv, .-trmv
