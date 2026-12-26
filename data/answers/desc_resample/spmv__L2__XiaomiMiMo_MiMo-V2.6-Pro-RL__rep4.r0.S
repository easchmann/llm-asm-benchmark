# spmv :  y = M * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,  r9  = x,      8(%rsp) = y   (7th argument)
#
# CSR: rowptr[i] .. rowptr[i+1]-1 are the entries of row i.
#
# Only caller saved registers are used, no stack frame is created.

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %rsi           # rsi = y (ncols is not needed)
        testq   %rdi, %rdi
        jle     .Ldone

        # Align col/val with rowptr[0] (normally 0, handled generally).
        movq    (%rdx), %r10
        leaq    (%rcx, %r10, 8), %rcx   # col first used entry
        leaq    (%r8,  %r10, 8), %r8    # val first used entry

# ---------------------------------------------------------------------------
# row loop:  rdi = rows left, rsi = y, rdx = &rowptr[i],
#            rcx = &col[rowptr[i]], r8 = &val[rowptr[i]], r9 = x
# ---------------------------------------------------------------------------
.Lrow:
        movq    (%rdx), %r10            # s = rowptr[i]
        movq    8(%rdx), %r11           # e = rowptr[i+1]
        addq    $8, %rdx                # rowptr[i+1] becomes the next start
        subq    %r10, %r11              # n = e - s
        jle     .Lempty

        # clear the eight accumulators
        xorps   %xmm0, %xmm0
        xorps   %xmm1, %xmm1
        xorps   %xmm2, %xmm2
        xorps   %xmm3, %xmm3
        xorps   %xmm4, %xmm4
        xorps   %xmm5, %xmm5
        xorps   %xmm6, %xmm6
        xorps   %xmm7, %xmm7

        movq    %r11, %rax              # rax = n
        andq    $7, %rax                # rax = n mod 8
        shrq    $3, %r11                # r11 = n / 8  (whole 8-blocks)

        # ---- tail: n mod 8 entries (4 + 2 + 1) ------------------------
        testq   $4, %rax
        jz      1f
        movq    (%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm4
        mulsd   (%r8), %xmm4
        movq    8(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm5
        mulsd   8(%r8), %xmm5
        movq    16(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm6
        mulsd   16(%r8), %xmm6
        movq    24(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm7
        mulsd   24(%r8), %xmm7
        addq    $32, %rcx
        addq    $32, %r8
1:
        testq   $2, %rax
        jz      1f
        movq    (%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm2
        mulsd   (%r8), %xmm2
        movq    8(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm3
        mulsd   8(%r8), %xmm3
        addq    $16, %rcx
        addq    $16, %r8
1:
        testq   $1, %rax
        jz      1f
        movq    (%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm1
        mulsd   (%r8), %xmm1
        addq    $8, %rcx
        addq    $8, %r8
1:
        # ---- main loop: 8 entries per iteration ------------------------
        testq   %r11, %r11
        jz      .Lsum

.Lchunk:
        movq    (%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   (%r8), %xmm8
        addsd   %xmm8, %xmm0

        movq    8(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   8(%r8), %xmm8
        addsd   %xmm8, %xmm1

        movq    16(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   16(%r8), %xmm8
        addsd   %xmm8, %xmm2

        movq    24(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   24(%r8), %xmm8
        addsd   %xmm8, %xmm3

        movq    32(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   32(%r8), %xmm8
        addsd   %xmm8, %xmm4

        movq    40(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   40(%r8), %xmm8
        addsd   %xmm8, %xmm5

        movq    48(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   48(%r8), %xmm8
        addsd   %xmm8, %xmm6

        movq    56(%rcx), %r10
        movsd   (%r9, %r10, 8), %xmm8
        mulsd   56(%r8), %xmm8
        addsd   %xmm8, %xmm7

        addq    $64, %rcx
        addq    $64, %r8
        decq    %r11
        jnz     .Lchunk

        # ---- combine the eight partial sums ---------------------------
.Lsum:
        unpcklpd %xmm1, %xmm0           # [a0, a1]
        unpcklpd %xmm3, %xmm2           # [a2, a3]
        unpcklpd %xmm5, %xmm4           # [a4, a5]
        unpcklpd %xmm7, %xmm6           # [a6, a7]
        addpd    %xmm2, %xmm0           # [a0+a2, a1+a3]
        addpd    %xmm6, %xmm4           # [a4+a6, a5+a7]
        addpd    %xmm4, %xmm0           # [even, odd]
        movapd   %xmm0, %xmm1
        psrldq   $8, %xmm1
        addsd    %xmm1, %xmm0

.Lstore:
        movsd    %xmm0, (%rsi)           # y[i] = sum
        addq     $8, %rsi
        decq     %rdi
        jnz      .Lrow

.Ldone:
        ret

.Lempty:
        xorps    %xmm0, %xmm0            # empty row -> y[i] = 0
        jmp      .Lstore

        .size   spmv, .-spmv
