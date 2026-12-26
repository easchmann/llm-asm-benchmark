    .text
    .globl trmv
    .type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rdi, %r11
    shlq    $3, %r11            # row stride in bytes
    xorq    %r8, %r8            # i = 0
    movq    %rsi, %r9           # row pointer
.Louter:
    leaq    1(%r8), %r10        # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax          # j = 0
    movq    %r10, %rsi
    andq    $-8, %rsi           # len8
    jz      .Lafter8
.Lloop8:
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      .Lloop8
.Lafter8:
    leaq    4(%rax), %rsi
    cmpq    %r10, %rsi
    ja      .Lreduce
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    movq    %rsi, %rax
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %r10, %rax
    jae     .Lstore
.Ltail:
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    cmpq    %r10, %rax
    jb      .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r11, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter
    vzeroupper
.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
