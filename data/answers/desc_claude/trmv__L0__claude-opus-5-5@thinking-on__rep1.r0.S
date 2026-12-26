# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Ldone
        xorl    %r8d, %r8d              # i = 0
        movq    %rsi, %r9               # row pointer = L

.Lrow:
        leaq    1(%r8), %r10            # len = i + 1
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax              # j = 0

        movq    %r10, %r11
        andq    $-8, %r11               # len rounded down to multiple of 8
        jz      .L4

.L8:
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r9,%rax,8), %ymm3
        vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .L8

.L4:
        movq    %r10, %r11
        andq    $-4, %r11
        cmpq    %r11, %rax
        jae     .Lred
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax

.Lred:
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vunpckhpd   %xmm0, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0

.Ltail:
        cmpq    %r10, %rax
        jae     .Lstore
        vmovsd  (%r9,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
        leaq    (%r9,%rdi,8), %r9       # next row
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow

        vzeroupper
.Ldone:
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
