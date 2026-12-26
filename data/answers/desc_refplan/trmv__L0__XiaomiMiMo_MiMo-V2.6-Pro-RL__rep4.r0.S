/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * L is n x n, row-major, only the lower triangle (j <= i) may be read.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        xorl    %r8d, %r8d                  # i = 0

.Lrow_loop:
        leaq    1(%r8), %r10                # r10 = i + 1  (used entries in this row)
        movq    %r10, %r11
        andq    $-4, %r11                   # r11 = (i+1) & ~3  (vectorized count)

        xorl    %r9d, %r9d                  # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0         # 4-lane accumulator = 0

        testq   %r11, %r11
        jz      .Lreduce_done               # no vector part: sum is already 0

        # ---- vector part: j = 0 .. r11-1 (all satisfy j <= i, so they are valid)
        .p2align 4
.Lvector:
        vmovupd (%rsi,%r9,8), %ymm1         # L[i][j .. j+3]
        vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # * x[j .. j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r9
        cmpq    %r11, %r9
        jb      .Lvector

        # ---- horizontal reduction of ymm0 -> scalar sum in xmm0
        vextractf128 $1, %ymm0, %xmm1       # xmm1 = [c, d]
        vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = [a+c, b+d]
        vhaddpd %xmm0, %xmm0, %xmm0         # xmm0[0] = a+b+c+d

.Lreduce_done:
        # ---- scalar tail: j = r11 .. i (r9 already equals r11 here)
        cmpq    %r10, %r9
        jae     .Lstore
        .p2align 4
.Lscalar:
        vmovsd  (%rsi,%r9,8), %xmm2
        vmulsd  (%rdx,%r9,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %r9
        cmpq    %r10, %r9
        jb      .Lscalar

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)         # y[i] = sum

        leaq    (%rsi,%rdi,8), %rsi         # L += n (next row, 8*n bytes)
        addq    $1, %r8
        cmpq    %rdi, %r8
        jb      .Lrow_loop

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
