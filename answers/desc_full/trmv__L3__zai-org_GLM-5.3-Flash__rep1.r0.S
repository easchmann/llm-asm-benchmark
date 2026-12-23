# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y = L * x, where L is an n x n lower-triangular matrix (row-major,
# entries above the diagonal are garbage and ignored), x and y have n elements.
#
# For each row i (0-based):
#     y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
#
# Strategy: per row, vectorize the dot product over the contiguous prefix of
# the row (j = 0 .. i) with 4-wide AVX multiply/add, then finish the remainder
# (0..3 elements) with scalar AVX operations, horizontally sum and store.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

        .text

        .globl  trmv
        .type   trmv, @function
trmv:
        /* rdi = n, rsi = L, rdx = x, rcx = y */

        xor     %r8d, %r8d              /* i = 0 */

.Lrow_loop:
        /* rax = len = i + 1 (number of valid elements in this row) */
        lea     1(%r8), %rax

        /* r9 = row pointer = L + i * n (elements), i.e. L + i*n*8 bytes */
        mov     %r8, %r9
        imul    %rdi, %r9
        lea     (%rsi,%r9,8), %r9

        mov     %rdx, %r10              /* r10 = walking pointer into x */
        mov     %r9,  %r11              /* r11 = walking pointer into row of L */

        vxorpd  %ymm4, %ymm4, %ymm4     /* vector accumulator */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar accumulator for remainder */

        cmp     $4, %rax
        jb      .Ltail

.Lvec:  /* process 4 doubles per iteration while len >= 4 */
        vmovupd (%r11), %ymm0
        vmovupd (%r10), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        add     $32, %r11
        add     $32, %r10
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lvec

.Ltail: /* handle remaining 0..3 elements scalar */
        test    %rax, %rax
        jz      .Lstore
.Lscl:
        vmovsd  (%r10), %xmm1           /* x[j] */
        vmulsd  (%r11), %xmm1, %xmm1    /* x[j] * L[i][j] */
        vaddsd  %xmm1, %xmm6, %xmm6
        add     $8, %r11
        add     $8, %r10
        dec     %rax
        jnz     .Lscl

.Lstore:
        /* horizontal sum of ymm4: total = s0+s1+s2+s3 */
        vextractf128 $1, %ymm4, %xmm0     /* xmm0 = [s2, s3] */
        vaddpd  %xmm0, %xmm4, %xmm0       /* xmm0 = [s0+s2, s1+s3] */
        vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0 = [total, total] */
        vaddsd  %xmm6, %xmm0, %xmm0       /* add scalar remainder */
        vmovsd  %xmm0, (%rcx,%r8,8)       /* y[i] = total */

        inc     %r8
        cmp     %rdi, %r8
        jb      .Lrow_loop

        vzeroupper
        ret

        .size   trmv, .-trmv
