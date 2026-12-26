    .text
    .globl trmv
    .type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r8, %r8                # i = 0
    leaq    (,%rdi,8), %r9          # row stride in bytes
.Lrow:
    leaq    1(%r8), %rax            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %r10, %r10              # j = 0

.L8:
    leaq    8(%r10), %r11
    cmpq    %rax, %r11
    ja      .L4
    vmovupd (%rsi,%r10,8), %ymm2
    vmovupd 32(%rsi,%r10,8), %ymm3
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r10,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    movq    %r11, %r10
    jmp     .L8

.L4:
    leaq    4(%r10), %r11
    cmpq    %rax, %r11
    ja      .Lreduce
    vmovupd (%rsi,%r10,8), %ymm2
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    movq    %r11, %r10

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rax, %r10
    jae     .Lstore
    vmovsd  (%rsi,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r9, %rsi               # next row
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
