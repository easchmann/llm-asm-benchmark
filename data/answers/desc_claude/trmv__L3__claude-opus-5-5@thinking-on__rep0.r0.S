# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
# y[i] = sum_{j=0..i} L[i*n+j] * x[j]

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorq    %r9, %r9                # i = 0
    movq    %rsi, %r8               # r8 = &L[i*n]
    leaq    (,%rdi,8), %r10         # row stride in bytes

.Lrow:
    leaq    1(%r9), %r11            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm2, %ymm2, %ymm2     # acc1
    xorq    %rax, %rax              # j = 0

    # 8 elements per iteration, two accumulators
.Lvec8:
    leaq    8(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lvec4
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%r8,%rax,8), %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    movq    %rsi, %rax
    jmp     .Lvec8

    # at most one block of 4
.Lvec4:
    leaq    4(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lreduce
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rsi, %rax

.Lreduce:
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail
.Lscalar:
    cmpq    %r11, %rax
    jae     .Lstore
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)
    addq    %r10, %r8
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
