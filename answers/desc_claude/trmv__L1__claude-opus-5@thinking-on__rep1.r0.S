# trmv: y[i] = sum_{j=0}^{i} L[i][j] * x[j]   (lower-triangular mat-vec)
#
# System V AMD64:
#   rdi = n
#   rsi = L   (row-major, n x n, only j <= i used)
#   rdx = x
#   rcx = y
#
# Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r8, %r8                # i = 0

# ---------------------------------------------------------------- row loop
.Lrow:
        leaq    1(%r8), %r9             # len = i + 1
        xorq    %r10, %r10              # j = 0

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r9, %r11
        subq    $16, %r11               # r11 = len - 16
        js      .Lred16                 # fewer than 16 elements

# ------------------------------------------------- 16 doubles per iteration
.L16:
        vmovupd (%rdx,%r10,8),   %ymm4
        vmovupd 32(%rdx,%r10,8), %ymm5
        vmovupd 64(%rdx,%r10,8), %ymm6
        vmovupd 96(%rdx,%r10,8), %ymm7

        vmulpd  (%rsi,%r10,8),   %ymm4, %ymm4
        vmulpd  32(%rsi,%r10,8), %ymm5, %ymm5
        vmulpd  64(%rsi,%r10,8), %ymm6, %ymm6
        vmulpd  96(%rsi,%r10,8), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %r10
        cmpq    %r10, %r11              # continue while j <= len-16
        jge     .L16

.Lred16:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

# -------------------------------------------------- 4 doubles per iteration
        movq    %r9, %r11
        subq    $4, %r11                # r11 = len - 4
.L4:
        cmpq    %r10, %r11
        jl      .Lhsum
        vmovupd (%rdx,%r10,8), %ymm4
        vmulpd  (%rsi,%r10,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .L4

# ------------------------------------------------------- horizontal reduce
.Lhsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

# ------------------------------------------------------------ scalar tail
.L1:
        cmpq    %r9, %r10
        jge     .Lstore
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  (%rsi,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r10
        jmp     .L1

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)

        leaq    (%rsi,%rdi,8), %rsi     # advance to next row
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
