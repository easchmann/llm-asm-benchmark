# trmv(long n, const double *L, const double *x, double *y)
#
# y = L * x, where L is an n x n row-major matrix and only its lower
# triangle (j <= i) is used.
#
# System V x86-64:  n -> rdi, L -> rsi, x -> rdx, y -> rcx
# Only caller-saved registers are used, no stack frame, no calls.

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        xorq    %r8, %r8            # i = 0 (row index)

.Lrow:
        leaq    1(%r8), %r10        # r10 = i+1: entries used in this row
        movq    %r10, %r11
        andq    $-4, %r11           # r11 = (i+1) & ~3: vectorized count

        vxorpd  %ymm0, %ymm0, %ymm0 # 4-lane accumulator = 0
        xorq    %r9, %r9            # j = 0
        cmpq    %r11, %r9
        jae     .Lreduce            # nothing to vectorize (i+1 < 4)

# ---- vector part: j = 0 .. r11-1, 4 doubles per iteration --------
.Lvec:
        vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
        vmovupd (%rdx,%r9,8), %ymm2     # x[j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 += L*x
        addq    $4, %r9
        cmpq    %r11, %r9
        jb      .Lvec

# ---- horizontal reduction of the 4-lane accumulator -------------
# ymm0 = [s0,s1,s2,s3]  ->  xmm1[0] = s0+s1+s2+s3
.Lreduce:
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2,s3]
        vaddpd  %xmm1, %xmm0, %xmm1     # xmm1 = [s2+s0, s3+s1]
        vhaddpd %xmm1, %xmm1, %xmm1     # xmm1 = [sum, sum]

# ---- scalar tail: j = r11 .. i ----------------------------------
        cmpq    %r10, %r11
        jae     .Lstore
.Lscalar:
        vmovsd  (%rsi,%r11,8), %xmm2    # L[i][j]
        vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $1, %r11
        cmpq    %r10, %r11
        jb      .Lscalar

# ---- store y[i] and advance to the next row ---------------------
.Lstore:
        vmovsd  %xmm1, (%rcx,%r8,8)     # y[i] = sum
        leaq    (%rsi,%rdi,8), %rsi     # row pointer += 8*n
        addq    $1, %r8
        cmpq    %rdi, %r8
        jb      .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
