# trmv: lower-triangular matrix-vector product for row-major packed n x n
# matrices of doubles.
#
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# For each row i, y[i] = sum_{j=0}^{i} L[i*n + j] * x[j], computed as a dot
# product of the contiguous lower-triangle segment L[i*n .. i*n+i] with
# x[0..i]. Elements above the diagonal are never touched.

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        movq    %rdi, %r9               # r9 = n
        shlq    $3, %r9                 # r9 = row stride in bytes (8*n)

        xorl    %r8d, %r8d              # r8 = i = 0
                                        # rsi already points at row 0

.Lrow:                                  # --- one iteration per row i ---
        leaq    1(%r8), %r11            # r11 = len = i + 1
        movq    %r11, %rax
        andq    $-4, %rax               # rax = vecbound = len & ~3

        vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = vector accumulator = 0
        xorl    %r10d, %r10d            # r10 = j = 0

        cmpq    %rax, %r10              # while (j < vecbound)
        jae     .Lvecdone
.Lvec:
        vmovupd (%rsi,%r10,8), %ymm1    # L[i*n + j .. j+3]
        vmulpd  (%rdx,%r10,8), %ymm1, %ymm1  # * x[j .. j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        cmpq    %rax, %r10
        jb      .Lvec
.Lvecdone:

        # Reduce the 4 lanes of ymm0 to one scalar in xmm0 (lane 0).
        vextractf128 $1, %ymm0, %xmm2   # xmm2 = high 128 bits
        vaddpd  %xmm2, %xmm0, %xmm0     # lane0 = a0+a2, lane1 = a1+a3
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1.lane0 = xmm0.lane1
        vaddsd  %xmm1, %xmm0, %xmm0     # total in xmm0.lane0

        cmpq    %r11, %r10              # while (j < len)  (len mod 4 items)
        jae     .Ltaildone
.Ltail:
        vmovsd  (%rsi,%r10,8), %xmm2    # L[i*n + j]
        vmulsd  (%rdx,%r10,8), %xmm2, %xmm2  # * x[j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %r10
        cmpq    %r11, %r10
        jb      .Ltail
.Ltaildone:

        vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = total

        addq    %r9, %rsi               # advance to row i+1 of L
        addq    $1, %r8                 # i++
        cmpq    %rdi, %r8
        jb      .Lrow                   # loop while i < n

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
