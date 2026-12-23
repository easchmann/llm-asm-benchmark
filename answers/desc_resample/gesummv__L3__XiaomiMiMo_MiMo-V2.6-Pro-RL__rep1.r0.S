# gesummv(long n, double alpha, double beta,
#         const double *A, const double *B, double *tmp,
#         const double *x, double *y)
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
#
# System V AMD64 argument registers:
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta
#   %rsi = A, %rdx = B, %rcx = tmp (unused, scratch only),
#   %r8  = x, %r9 = y
#
# Register usage inside the loop nest (only caller-saved regs are touched):
#   %rdi = n                    (invariant)
#   %r11 = pointer to A[i][0]   (advanced by n*8 after each row)
#   %rdx = pointer to B[i][0]   (advanced by n*8 after each row)
#   %r8  = x base               (invariant)
#   %r9  = &y[i]                (advanced by 8 after each row)
#   %rax = i
#   %r10 = j                    (element index inside the row)
#   %rcx = remaining elements in the row
#   %ymm2/%ymm3 = A-row accumulators (two 4-lane partial sums)
#   %ymm4/%ymm5 = B-row accumulators (two 4-lane partial sums)
#   %xmm10/%xmm11 = scalar-tail accumulators for A / B

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        xorq    %rax, %rax              # i = 0
        testq   %rdi, %rdi
        jle     .Lret

        .p2align 4
.Lrow:                                  # --- start of row i ---
        vpxor   %ymm2,  %ymm2,  %ymm2   # accA0 = 0
        vpxor   %ymm3,  %ymm3,  %ymm3   # accA1 = 0
        vpxor   %ymm4,  %ymm4,  %ymm4   # accB0 = 0
        vpxor   %ymm5,  %ymm5,  %ymm5   # accB1 = 0
        vpxor   %ymm10, %ymm10, %ymm10  # tail sum for A
        vpxor   %ymm11, %ymm11, %ymm11  # tail sum for B

        xorq    %r10, %r10              # j = 0
        movq    %rdi, %rcx              # remaining = n

        # ---- main loop: 8 doubles (two 4-wide chunks) per iteration ----
        cmpq    $8, %rcx
        jb      .L4
        .p2align 4
.L8:
        vmovupd (%r11,%r10,8),   %ymm6  # A[i][j .. j+3]
        vmovupd 32(%r11,%r10,8), %ymm7  # A[i][j+4 .. j+7]
        vmovupd (%r8,%r10,8),    %ymm8  # x[j .. j+3]
        vmovupd 32(%r8,%r10,8),  %ymm9  # x[j+4 .. j+7]

        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        vmovupd (%rdx,%r10,8),   %ymm6  # B[i][j .. j+3]
        vmovupd 32(%rdx,%r10,8), %ymm7  # B[i][j+4 .. j+7]

        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5

        addq    $8, %r10
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .L8

        # ---- one 4-wide chunk if enough elements remain ----
.L4:
        cmpq    $4, %rcx
        jb      .Ls
        vmovupd (%r11,%r10,8), %ymm6    # A[i][j .. j+3]
        vmovupd (%r8,%r10,8),  %ymm8    # x[j .. j+3]
        vmovupd (%rdx,%r10,8), %ymm7    # B[i][j .. j+3]
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm4, %ymm4
        addq    $4, %r10
        subq    $4, %rcx

        # ---- scalar leftovers (0..3 elements) ----
.Ls:
        testq   %rcx, %rcx
        jz      .Lred
        .p2align 4
.Lsl:
        vmovsd  (%r8,%r10,8),  %xmm8     # x[j]
        vmovsd  (%r11,%r10,8), %xmm6     # A[i][j]
        vmovsd  (%rdx,%r10,8), %xmm7     # B[i][j]
        vmulsd  %xmm8, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm10, %xmm10
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm11, %xmm11
        incq    %r10
        decq    %rcx
        jnz     .Lsl

        # ---- horizontal reduction and final scaling ----
.Lred:
        vaddpd  %ymm3, %ymm2, %ymm2     # A partials in 4 lanes
        vaddpd  %ymm5, %ymm4, %ymm4     # B partials in 4 lanes

        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vshufpd $1, %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm10, %xmm2, %xmm2    # %xmm2 = sum_j A[i][j]*x[j]

        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vshufpd $1, %xmm4, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm11, %xmm4, %xmm4    # %xmm4 = sum_j B[i][j]*x[j]

        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sumA
        vmulsd  %xmm1, %xmm4, %xmm4     # beta  * sumB
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)            # y[i] = ...

        # ---- next row ----
        leaq    (%r11,%rdi,8), %r11     # A row pointer += n
        leaq    (%rdx,%rdi,8), %rdx     # B row pointer += n
        addq    $8, %r9                 # &y[i+1]
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lrow

.Lret:
        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
