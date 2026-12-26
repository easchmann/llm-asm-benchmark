/*
 * atax -- y = A^T * (A*x),  x86-64 / AVX implementation
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 calling convention:
 *      rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 * A is row-major, element (i,j) is at A[i*n + j].
 *
 * Only caller-saved registers are used; the stack is never touched.
 * Vector width is 4 doubles (256 bit), vector loops handle columns
 * 0 .. (n & -4)-1, scalar loops handle the remaining n % 4 columns.
 * All data accesses are unaligned (arrays are only 8-byte aligned).
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        /* r11 = n & -4 : column index where the 4-wide loops stop */
        movq    %rsi, %r11
        andq    $-4, %r11

        /* ---------------- y[j] = 0.0 for all j ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jge     .Ly_vec_done
.Ly_vec:
        vmovupd %ymm0, (%r8, %r10, 8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Ly_vec
.Ly_vec_done:
        cmpq    %rsi, %r10
        jge     .Ly_sca_done
.Ly_sca:
        vmovsd  %xmm0, (%r8, %r10, 8)
        incq    %r10
        cmpq    %rsi, %r10
        jl      .Ly_sca
.Ly_sca_done:

        /* ---------------- loop over the m rows of A ---------------- */
        testq   %rdi, %rdi
        jle     .Lfinish

.Lrow:
        /* ---- s = sum_j A[i][j] * x[j] ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jge     .Ldot_vec_done
.Ldot_vec:
        vmovupd (%rdx, %r10, 8), %ymm1       /* A[i][j..j+3] */
        vmovupd (%rcx, %r10, 8), %ymm2       /* x[j..j+3]    */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Ldot_vec
.Ldot_vec_done:
        /* horizontal reduction of the four partial sums */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm2
        vpermilpd $1, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm4

        /* scalar tail of the dot product */
        cmpq    %rsi, %r10
        jge     .Ldot_sca_done
.Ldot_sca:
        vmovsd  (%rdx, %r10, 8), %xmm1
        vmulsd  (%rcx, %r10, 8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        incq    %r10
        cmpq    %rsi, %r10
        jl      .Ldot_sca
.Ldot_sca_done:
        /* tmp[i] = s, then broadcast s into all four lanes of ymm5
           (xmm5 lane 0 also serves as the scalar s for the tail loop) */
        vmovsd  %xmm4, (%r9)
        vbroadcastsd (%r9), %ymm5

        /* ---- y[j] += A[i][j] * s ---- */
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jge     .Lup_vec_done
.Lup_vec:
        vmovupd (%rdx, %r10, 8), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1          /* A[i][j..j+3] * s */
        vmovupd (%r8, %r10, 8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%r8, %r10, 8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Lup_vec
.Lup_vec_done:
        cmpq    %rsi, %r10
        jge     .Lup_sca_done
.Lup_sca:
        vmovsd  (%rdx, %r10, 8), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1
        vaddsd  (%r8, %r10, 8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8, %r10, 8)
        incq    %r10
        cmpq    %rsi, %r10
        jl      .Lup_sca
.Lup_sca_done:

        /* next row:   A += n ,  tmp += 1 */
        leaq    (%rdx, %rsi, 8), %rdx
        addq    $8, %r9
        decq    %rdi
        jg      .Lrow

.Lfinish:
        vzeroupper
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
