# -----------------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Computes (A is n x n, row-major, element (i,j) at A[i*n+j]):
#     x1[i] += sum_j A[i*n+j] * y_1[j]        (A   * y_1 added to x1)
#     x2[i] += sum_j A[j*n+i] * y_2[j]        (A^T * y_2 added to x2)
#
# x1/x2 are read-modify-write: initial values are preserved and accumulated.
#
# Strategy: a single pass over the rows of A.  For every row i, the vector
# loop simultaneously
#   - accumulates the dot product A[i][:] * y_1[:]  (finally added to x1[i])
#   - scatters A[i][:] * broadcast(y_2[i]) in place into x2[:]
# The dot product uses 4-wide AVX chunks unrolled to 8 with two independent
# accumulators; 4-wide and scalar clean-up loops handle n % 8 / n % 4.
# Only plain AVX instructions are used (no FMA3, no AVX-512, no calls).
#
# Register map (System V AMD64):
#   entry: rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A
#   r10 = n             r11 = &A[i][0]      rax = i (row index)
#   rsi = &x1[i]        r13 = j (col index) r14 = n & ~3   r15 = n & ~7
#   rdx = x2 base       rcx = y_1 base      r8  = y_2 base (all constant)
#   ymm0/ymm1 dot accumulators, ymm4 = y_2[i] broadcast,
#   ymm2/6/7/8 temporaries, xmm5 scalar-tail dot accumulator
# -----------------------------------------------------------------------------

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        push    %r13                    # save callee-saved regs we clobber
        push    %r14
        push    %r15

        mov     %rdi, %r10              # r10 = n
        mov     %r10, %r14
        and     $-4,  %r14              # r14 = n & ~3   (4-wide limit)
        mov     %r10, %r15
        and     $-8,  %r15              # r15 = n & ~7   (8-wide limit)
        mov     %r9,  %r11              # r11 = &A[0][0]
        xor     %eax, %eax              # rax = i = 0

        .p2align 4
.Lrow:                                  # ---------- process row i --------
        vbroadcastsd (%r8,%rax,8), %ymm4 # ymm4 = { y_2[i] x4 }

        vxorpd  %xmm0, %xmm0, %xmm0      # ymm0 = dot accumulator #1
        vxorpd  %xmm1, %xmm1, %xmm1      # ymm1 = dot accumulator #2
        vxorpd  %xmm5, %xmm5, %xmm5      # xmm5 = scalar-tail accumulator
        xor     %r13d, %r13d             # r13 = j = 0

        .p2align 4
.Lv8:                                   # ---------- 8 doubles/iter -------
        cmp     %r15, %r13
        jae     .Lv4
        vmovupd (%r11,%r13,8), %ymm2     # A[i][j .. j+3]
        vmulpd  %ymm4, %ymm2, %ymm6      # * y_2[i]            (for x2)
        vmovupd (%rcx,%r13,8), %ymm7     # y_1[j .. j+3]
        vmulpd  %ymm7, %ymm2, %ymm7      # A[i][:] * y_1[:]
        vaddpd  %ymm7, %ymm0, %ymm0
        vmovupd (%rdx,%r13,8), %ymm8     # x2[j .. j+3]
        vaddpd  %ymm6, %ymm8, %ymm8
        vmovupd %ymm8, (%rdx,%r13,8)     # x2[j .. j+3] += A*y_2[i]

        vmovupd 32(%r11,%r13,8), %ymm2   # A[i][j+4 .. j+7]
        vmulpd  %ymm4, %ymm2, %ymm6
        vmovupd 32(%rcx,%r13,8), %ymm7
        vmulpd  %ymm7, %ymm2, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd 32(%rdx,%r13,8), %ymm8
        vaddpd  %ymm6, %ymm8, %ymm8
        vmovupd %ymm8, 32(%rdx,%r13,8)

        add     $8, %r13
        jmp     .Lv8

        .p2align 4
.Lv4:                                   # ---------- 4 doubles/iter -------
        cmp     %r14, %r13
        jae     .Ltail
        vmovupd (%r11,%r13,8), %ymm2     # A[i][j .. j+3]
        vmulpd  %ymm4, %ymm2, %ymm6
        vmovupd (%rcx,%r13,8), %ymm7
        vmulpd  %ymm7, %ymm2, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        vmovupd (%rdx,%r13,8), %ymm8
        vaddpd  %ymm6, %ymm8, %ymm8
        vmovupd %ymm8, (%rdx,%r13,8)
        add     $4, %r13
        jmp     .Lv4

        .p2align 4
.Ltail:                                 # ---------- scalar tail (0..3) ---
        cmp     %r10, %r13
        jae     .Lfin
        vmovsd  (%r11,%r13,8), %xmm6     # a = A[i][j]
        vmulsd  (%rcx,%r13,8), %xmm6, %xmm7   # a * y_1[j]
        vaddsd  %xmm7, %xmm5, %xmm5
        vmulsd  %xmm4, %xmm6, %xmm7      # a * y_2[i]
        vmovsd  (%rdx,%r13,8), %xmm8     # x2[j]
        vaddsd  %xmm7, %xmm8, %xmm8
        vmovsd  %xmm8, (%rdx,%r13,8)     # x2[j] += a * y_2[i]
        inc     %r13
        jmp     .Ltail

.Lfin:                                  # ---- fold row dot into x1[i] ----
        vaddpd  %ymm1, %ymm0, %ymm0      # combine the two accumulators
        vextractf128 $1, %ymm0, %xmm1    # upper 128-bit half
        vaddpd  %xmm1, %xmm0, %xmm0      # pairwise sums
        vhaddpd %xmm0, %xmm0, %xmm0      # full sum in low lane
        vaddsd  %xmm5, %xmm0, %xmm0      # + scalar-tail products
        vaddsd  (%rsi), %xmm0, %xmm0     # + current x1[i]
        vmovsd  %xmm0, (%rsi)            # x1[i] = result

        add     $8, %rsi                 # -> &x1[i+1]
        lea     (%r11,%r10,8), %r11      # -> &A[i+1][0]
        inc     %rax                     # i++
        cmp     %r10, %rax
        jb      .Lrow

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
