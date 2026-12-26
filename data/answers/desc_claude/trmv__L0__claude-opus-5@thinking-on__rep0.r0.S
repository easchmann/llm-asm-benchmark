    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # row pointer = L
    leaq    0(,%rdi,8), %r10        # row stride in bytes = n*8

.Lrow:
    leaq    1(%r8), %r11            # len = i + 1

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %rax, %rax              # j = 0

    # ---- main loop: 16 elements per iteration ----
    movq    %r11, %rsi
    andq    $-16, %rsi              # count rounded down to multiple of 16
    jz      .Lblk4

.Lblk16:
    vmovupd 0(%r9,%rax,8), %ymm4
    vmovupd 32(%r9,%rax,8), %ymm5
    vmovupd 64(%r9,%rax,8), %ymm6
    vmovupd 96(%r9,%rax,8), %ymm7

    vmulpd  0(%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rsi, %rax
    jb      .Lblk16

    # ---- 4 elements per iteration ----
.Lblk4:
    movq    %r11, %rsi
    andq    $-4, %rsi
    cmpq    %rsi, %rax
    jae     .Lhoriz

.Lblk4loop:
    vmovupd 0(%r9,%rax,8), %ymm4
    vmulpd  0(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rsi, %rax
    jb      .Lblk4loop

    # ---- horizontal reduction ----
.Lhoriz:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---- scalar tail ----
.Ltail:
    cmpq    %r11, %rax
    jae     .Lstore
    vmovsd  0(%r9,%rax,8), %xmm4
    vmulsd  0(%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %r10, %r9               # next row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
