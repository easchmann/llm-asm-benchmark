    .text
    .globl trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#
# Only elements with j <= i are ever touched, so the (arbitrary) upper
# triangle is never read.

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8               # r8 = pointer to current row of L
    leaq    0(,%rdi,8), %r10        # r10 = row stride in bytes (n*8)
    xorq    %r9, %r9                # r9 = i = 0

.Lrow:
    leaq    1(%r9), %r11            # r11 = len = i+1 (elements in this row)

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    xorq    %rax, %rax              # j = 0

    # ---- 16 doubles per iteration (4 x ymm, 4 accumulators) ----
    movq    %r11, %rsi
    andq    $-16, %rsi              # limit = len & ~15
    cmpq    %rsi, %rax
    jge     .Lskip16
.L16:
    vmovupd   (%r8,%rax,8), %ymm4
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%r8,%rax,8), %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%r8,%rax,8), %ymm6
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd 96(%r8,%rax,8), %ymm7
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rsi, %rax
    jl      .L16
.Lskip16:

    # ---- 4 doubles per iteration ----
    movq    %r11, %rsi
    andq    $-4, %rsi               # limit = len & ~3
    cmpq    %rsi, %rax
    jge     .Lskip4
.L4:
    vmovupd   (%r8,%rax,8), %ymm4
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .L4
.Lskip4:

    # ---- horizontal reduction of the four ymm accumulators ----
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---- scalar tail (0..3 elements) ----
    cmpq    %r11, %rax
    jge     .Lstore
.Ltail:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r11, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    %r10, %r8               # next row of L
    addq    $1, %r9
    cmpq    %rdi, %r9
    jl      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
