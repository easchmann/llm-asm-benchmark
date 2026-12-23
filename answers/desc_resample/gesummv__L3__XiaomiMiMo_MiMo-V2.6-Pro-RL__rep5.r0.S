/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * Compute for every row i:
 *     y[i] = alpha * (sum_j A[i*n+j]*x[j]) + beta * (sum_j B[i*n+j]*x[j])
 *
 * SysV AMD64 argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp (unused, may stay untouched),
 *   r8  = x, r9 = y
 *
 * A and B are row-major n x n matrices, so n*8 is both the size of one row
 * and the byte length of x.  AVX2 is used; AVX-512 is not used.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi              # n <= 0 -> nothing to do
        jle     .Lexit

        leaq    (,%rdi,8), %r10         # r10 = row length in bytes (also len(x))
        leaq    (%r8,%r10,1), %rax      # rax = x + n   (one past the end of x)
        vmovapd %xmm0, %xmm14           # xmm14 = alpha  (kept whole run)
        vmovapd %xmm1, %xmm15           # xmm15 = beta

        # Outer loop: one row of A and one row of B per iteration.
        # rsi walks A rows, rdx walks B rows, r9 walks y.
        # r11 is reset to &x[0] for each row.
.Lrow:
        vpxor   %ymm0, %ymm0, %ymm0     # A dot accumulators (2 x 4 lanes)
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm8, %ymm8, %ymm8     # B dot accumulators (2 x 4 lanes)
        vpxor   %ymm9, %ymm9, %ymm9
        vpxor   %ymm10, %ymm10, %ymm10  # scalar remainders
        vpxor   %ymm11, %ymm11, %ymm11
        movq    %r8, %r11               # xp = &x[0]

        # ---- 8 doubles (64 bytes) per iteration, 2 independent accumulators
        # ---- per matrix keeps the add latencies off the critical path
.Lvec:
        leaq    64(%r11), %rcx          # need 8 doubles left in x
        cmpq    %rax, %rcx
        ja      .Lscalar

        vmovupd 0(%r11), %ymm12         # x[j .. j+3]
        vmovupd 32(%r11), %ymm13        # x[j+4 .. j+7]

        vmovupd 0(%rsi), %ymm3          # A row
        vmulpd  %ymm12, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm4
        vmulpd  %ymm13, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 0(%rdx), %ymm5          # B row
        vmulpd  %ymm12, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm8, %ymm8
        vmovupd 32(%rdx), %ymm6
        vmulpd  %ymm13, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm9, %ymm9

        addq    $64, %r11
        addq    $64, %rsi
        addq    $64, %rdx
        jmp     .Lvec

        # ---- remaining 0..7 elements of the row, scalar
.Lscalar:
        cmpq    %rax, %r11
        jae     .Lreduce
        vmovsd  0(%rsi), %xmm3
        vmulsd  0(%r11), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm10, %xmm10
        vmovsd  0(%rdx), %xmm5
        vmulsd  0(%r11), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm11, %xmm11
        addq    $8, %r11
        addq    $8, %rsi
        addq    $8, %rdx
        jmp     .Lscalar

        # ---- horizontal reductions: dotA -> xmm0, dotB -> xmm8
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm3   # high 128 bits
        vaddpd  %xmm3, %xmm0, %xmm0     # 2 partials
        vhaddpd %xmm0, %xmm0, %xmm0     # 1 partial
        vaddsd  %xmm10, %xmm0, %xmm0    # + scalar remainder      => dot(A,x)

        vaddpd  %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm5
        vaddpd  %xmm5, %xmm8, %xmm8
        vhaddpd %xmm8, %xmm8, %xmm8
        vaddsd  %xmm11, %xmm8, %xmm8    # + scalar remainder      => dot(B,x)

        # ---- y[i] = alpha * dotA + beta * dotB
        vmulsd  %xmm14, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)

        addq    $8, %r9                 # next y element
        decq    %rdi                    # next row
        jnz     .Lrow                   # rsi/rdx already point at the next rows

        vzeroupper
.Lexit:
        ret
        .size   gesummv, .-gesummv
