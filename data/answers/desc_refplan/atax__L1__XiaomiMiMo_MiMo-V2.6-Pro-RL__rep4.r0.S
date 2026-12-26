/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * A is m x n, row-major: A[i][j] == A[i*n + j].
 *
 * System V AMD64:
 *   rdi = m    rsi = n    rdx = A
 *   rcx = x    r8  = y    r9  = tmp
 *
 * Only caller-saved registers are used; the stack is never touched.
 * AVX (256-bit, 4 doubles per register) + scalar tails. Unaligned
 * loads/stores everywhere (arrays are only guaranteed 8-byte aligned).
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        mov     %rsi, %r11
        and     $-4, %r11               # r11 = n rounded down to a multiple of 4

        # ---------------------------------------------------------------
        # y = 0  (y is output only, its old contents are undefined)
        # ---------------------------------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %r10, %r10              # j = 0

.Lclr_vec:
        cmp     %r11, %r10
        jge     .Lclr_tail
        vmovupd %ymm0, (%r8,%r10,8)     # y[j..j+3] = 0
        add     $4, %r10
        jmp     .Lclr_vec

.Lclr_tail:
        cmp     %rsi, %r10
        jge     .Lrow_loop
        vmovsd  %xmm0, (%r8,%r10,8)     # y[j] = 0
        add     $1, %r10
        jmp     .Lclr_tail

        # ---------------------------------------------------------------
        # row loop:  rdi = remaining rows (m >= 1), rdx = &A[i][0],
        #            r9  = &tmp[i]
        # ---------------------------------------------------------------
        .p2align 4
.Lrow_loop:
        # ---- tmp[i] = sum_j A[i][j] * x[j] -----------------------------
        vxorpd  %ymm1, %ymm1, %ymm1     # 4 independent lane accumulators
        xor     %r10, %r10

.Ldot_vec:
        cmp     %r11, %r10
        jge     .Ldot_hsum
        vmovupd (%rdx,%r10,8), %ymm2    # A[i][j..j+3]
        vmulpd  (%rcx,%r10,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        add     $4, %r10
        jmp     .Ldot_vec

.Ldot_hsum:
        # fold the four lanes into scalar lane 0
        vextractf128 $1, %ymm1, %xmm4   # xmm4 = lanes 2,3
        vaddpd  %xmm4, %xmm1, %xmm1     # lane0 = l0+l2, lane1 = l1+l3
        vpermilpd $1, %xmm1, %xmm4      # swap the two lanes
        vaddsd  %xmm4, %xmm1, %xmm1     # lane0 = total

.Ldot_tail:                             # scalar remainder, j = r11 .. n-1
        cmp     %rsi, %r10
        jge     .Ldot_store
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        add     $1, %r10
        jmp     .Ldot_tail

.Ldot_store:
        vmovsd  %xmm1, (%r9)            # tmp[i] = s
        vbroadcastsd (%r9), %ymm3       # ymm3 = s,s,s,s

        # ---- y[j] += A[i][j] * s  -------------------------------------
        xor     %r10, %r10

.Lupd_vec:
        cmp     %r11, %r10
        jge     .Lupd_tail
        vmovupd (%rdx,%r10,8), %ymm2    # A[i][j..j+3]
        vmulpd  %ymm3, %ymm2, %ymm2     # * s
        vmovupd (%r8,%r10,8), %ymm1     # y[j..j+3]
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r10,8)
        add     $4, %r10
        jmp     .Lupd_vec

.Lupd_tail:                             # scalar remainder, j = r11 .. n-1
        cmp     %rsi, %r10
        jge     .Lrow_next
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2     # * s
        vaddsd  (%r8,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r10,8)
        add     $1, %r10
        jmp     .Lupd_tail

.Lrow_next:
        lea     (%rdx,%rsi,8), %rdx     # A row pointer += 8*n
        add     $8, %r9                 # tmp pointer += 1 element
        dec     %rdi
        jg      .Lrow_loop

        vzeroupper
        ret
        .size   atax, .-atax
