# ---------------------------------------------------------------------------
# long cholesky(long n, double *A);
#
# In-place Cholesky factorization of a symmetric positive definite matrix A,
# stored row-major (n x n).  Only the lower triangle is read/written:
#
#   for j = 0 .. n-1
#       d = A[j][j] - sum_{k<j} A[j][k]^2
#       if !(d > 0)      return j+1
#       A[j][j] = sqrt(d)
#       for i = j+1 .. n-1
#           A[i][j] = (A[i][j] - sum_{k<j} A[i][k]*A[j][k]) / A[j][j]
#   return 0
#
# System V AMD64 ABI:  n in %rdi, A in %rsi, return value in %rax.
#
# Register use:
#   %rdi = n                    (preserved)
#   %rsi = A                    (preserved)
#   %r8  = j (column index)
#   %r9  = &A[j*n] (base of row j, also the "x" vector of the dot products)
#   %r10 = base of current row i
#   %r11 = i (row index)
#   %rcx = j (length of the dot products)
#   %rax, %rdx = scratch (dot kernel)
#   %xmm15 = A[j][j] (sqrt(d)) kept for the divisions
# Only caller-saved registers are used, no calls are made.
# AVX 256-bit SIMD with SSE2 scalar tails (no AVX-512).
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        xorl    %r8d, %r8d              # j = 0
        movq    %rsi, %r9               # r9 = &A[j*n]  (row j)

.Lcol:
        cmpq    %rdi, %r8               # j >= n ?
        jge     .Lsuccess

        movq    %r8, %rcx               # rcx = j : length of dot products
        movq    %r9, %r10               # r10 = pointer to row i (starts at row j)
        movq    %r8, %r11               # r11 = i (starts at j)

.Lrow:
        cmpq    %rdi, %r11              # i >= n ?
        jge     .Lnextcol

        # ---- y = sum_{k=0}^{j-1} A[i*n+k] * A[j*n+k]  ->  %xmm0 ----
        vxorpd  %ymm0, %ymm0, %ymm0     # vector partial sums
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail partial sum

        xorl    %eax, %eax              # k = 0
        movq    %rcx, %rdx              # number of elements left
        cmpq    $16, %rdx
        jb      .Ltail16

.Lk16:                                  # 16 elements per iteration, 4 accumulators
        vmovupd (%r9,%rax,8),    %ymm4
        vmulpd  (%r10,%rax,8),   %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0,    %ymm0
        vmovupd 32(%r9,%rax,8),  %ymm4
        vmulpd  32(%r10,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1,    %ymm1
        vmovupd 64(%r9,%rax,8),  %ymm4
        vmulpd  64(%r10,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2,    %ymm2
        vmovupd 96(%r9,%rax,8),  %ymm4
        vmulpd  96(%r10,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3,    %ymm3
        addq    $16, %rax
        subq    $16, %rdx
        cmpq    $16, %rdx
        jae     .Lk16

.Ltail16:
        cmpq    $8, %rdx
        jb      .Ltail8
        vmovupd (%r9,%rax,8),   %ymm4
        vmulpd  (%r10,%rax,8),  %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0,   %ymm0
        vmovupd 32(%r9,%rax,8), %ymm4
        vmulpd  32(%r10,%rax,8),%ymm4, %ymm4
        vaddpd  %ymm4, %ymm1,   %ymm1
        addq    $8, %rax
        subq    $8, %rdx

.Ltail8:
        cmpq    $4, %rdx
        jb      .Ltail4
        vmovupd (%r9,%rax,8),   %ymm4
        vmulpd  (%r10,%rax,8),  %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0,   %ymm0
        addq    $4, %rax
        subq    $4, %rdx

.Ltail4:
        testq   %rdx, %rdx
        jz      .Lsum
.Lk1:                                   # 1..3 remaining elements (must not clobber ymm0..3)
        vmovsd  (%r9,%rax,8),   %xmm4
        vmulsd  (%r10,%rax,8),  %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5,   %xmm5
        addq    $1, %rax
        decq    %rdx
        jnz     .Lk1

.Lsum:                                  # horizontal reduction -> %xmm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0     # y in %xmm0

        # ---- first row is the diagonal, all others update column j ----
        cmpq    %r9, %r10               # i == j ?
        je      .Ldiag

        # A[i*n+j] = (A[i*n+j] - y) / A[j*n+j]
        vmovsd  (%r10,%rcx,8), %xmm1    # A[i*n+j]
        vsubsd  %xmm0, %xmm1, %xmm1     # A[i*n+j] - y
        vdivsd  %xmm15, %xmm1, %xmm1    # / A[j*n+j]
        vmovsd  %xmm1, (%r10,%rcx,8)
        jmp     .Lrowadv

.Ldiag:
        vmovsd  (%r9,%rcx,8),  %xmm1    # A[j*n+j]
        vsubsd  %xmm0, %xmm1, %xmm1     # d = A[j][j] - sum
        vxorpd  %xmm2, %xmm2, %xmm2     # +0.0
        vucomisd %xmm2, %xmm1           # d ? 0.0
        jbe     .Lfail                  # d <= 0 or unordered (NaN) -> failure
        vsqrtsd %xmm1, %xmm1, %xmm1     # s = sqrt(d)
        vmovsd  %xmm1, (%r9,%rcx,8)     # A[j*n+j] = s
        vmovsd  %xmm1, %xmm15           # keep divisor for the column update

.Lrowadv:
        leaq    (%r10,%rdi,8), %r10     # advance to next row
        incq    %r11
        jmp     .Lrow

.Lnextcol:
        leaq    (%r9,%rdi,8), %r9       # row j+1 base
        incq    %r8
        jmp     .Lcol

.Lfail:
        leaq    1(%r8), %rax            # return j + 1
        ret

.Lsuccess:
        xorl    %eax, %eax              # return 0
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
