    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # r9 = row pointer (L + i*n)
    leaq    (,%rdi,8), %r10         # r10 = row stride in bytes

.Lrow:
    leaq    1(%r8), %r11            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax              # j = 0

    movq    %r11, %rsi
    andq    $-8, %rsi               # limit for 8-wide loop
.Lloop8:
    cmpq    %rsi, %rax
    jae     .Ldone8
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    jmp     .Lloop8
.Ldone8:
    movq    %r11, %rsi
    andq    $-4, %rsi
    cmpq    %rsi, %rax
    jae     .Lreduce
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %r11, %rax
    jae     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r10, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
