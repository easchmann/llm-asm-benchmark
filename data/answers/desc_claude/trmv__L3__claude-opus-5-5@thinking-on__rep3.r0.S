# void trmv(long n, const double *L, const double *x, double *y)
# Computes y = L * x, where L is lower triangular (j <= i), row-major n x n.
# Arguments (System V): rdi = n, rsi = L, rdx = x, rcx = y

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorq    %r9, %r9                # i = 0
    movq    %rsi, %r8               # r8 = pointer to row i
    leaq    (,%rdi,8), %r10         # r10 = row stride in bytes

.Lrow:
    leaq    1(%r9), %r11            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # two accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax              # j = 0

.L8check:                           # 8 elements per iteration
    leaq    8(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .L4check
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r8,%rax,8), %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    movq    %rsi, %rax
    jmp     .L8check

.L4check:                           # at most one block of 4
    leaq    4(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lreduce
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    movq    %rsi, %rax

.Lreduce:                           # horizontal sum into xmm0[0]
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:                           # remaining 0..3 elements
    cmpq    %r11, %rax
    jae     .Lstore
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)     # y[i] = sum
    addq    %r10, %r8               # next row
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
