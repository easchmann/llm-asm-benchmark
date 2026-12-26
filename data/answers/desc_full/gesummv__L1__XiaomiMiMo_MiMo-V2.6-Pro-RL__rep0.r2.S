# -----------------------------------------------------------------------
#  void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y);
#
#  System V AMD64 ABI:
#       rdi = n   |  xmm0 = alpha
#       rsi = A   |  xmm1 = beta
#       rdx = B
#       rcx = tmp
#       r8  = x
#       r9  = y
#
#  A and B are n x n row-major: A[i][j] = A[i*n + j].
#
#      for each row i:
#          tmp[i] = sum_j A[i][j]*x[j]
#          y[i]   = sum_j B[i][j]*x[j]
#          y[i]   = alpha*tmp[i] + beta*y[i]
#
#  Kernel: 8 doubles per iteration with AVX 256-bit ops (2 x 4 lanes for A
#  and for B), plus a scalar tail of 0..7 elements.
#
#  Note: a VEX-encoded *scalar* instruction (vmovsd / vaddsd / vmulsd ...)
#  zeroes bits [MAXVL-1:128] of its destination ymm register.  Therefore the
#  scalar tail accumulators (xmm10 = A tail, xmm11 = B tail) live in registers
#  never used as vectors, and the vector accumulators (ymm0..ymm3) are reduced
#  with 256-bit / XMM ops only after the vector loop is finished.  The scalar
#  copies of alpha/beta use vmovapd (VMOVD/Ups register-register form), since
#  VEX vmovsd has no 2-operand register-register form.
#
#  Only caller-saved registers are used -> pure leaf function, no frame.
# -----------------------------------------------------------------------

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vmovapd %xmm0, %xmm12           # xmm12 = alpha   (keep scalars aside)
        vmovapd %xmm1, %xmm13           # xmm13 = beta

        movq    %rdi, %r11              # r11 = n
        movq    %rdi, %r10              # r10 = rows left

# ------------------------- one row -------------------------------------
.Lrow:
        xorl    %edi, %edi              # j = 0

        vxorpd  %ymm0, %ymm0, %ymm0     # A accumulators (4+4 lanes)
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2     # B accumulators (4+4 lanes)
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm10, %ymm10, %ymm10  # scalar tail accumulators (A / B)
        vxorpd  %ymm11, %ymm11, %ymm11

        # ---- 8-wide vector body for j in [0, n & ~7) --------------------
        movq    %r11, %rax
        andq    $-8, %rax
        cmpq    %rax, %rdi
        jge     .Ltail

.Lv8:
        vmovupd (%r8,%rdi,8),   %ymm4           # x[j..j+3]
        vmovupd 32(%r8,%rdi,8), %ymm5           # x[j+4..j+7]

        vmulpd  (%rsi,%rdi,8),   %ymm4, %ymm6   # A chunk 0 * x chunk 0
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  32(%rsi,%rdi,8), %ymm5, %ymm7   # A chunk 1 * x chunk 1
        vaddpd  %ymm7, %ymm1, %ymm1

        vmulpd  (%rdx,%rdi,8),   %ymm4, %ymm6   # B chunk 0 * x chunk 0
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  32(%rdx,%rdi,8), %ymm5, %ymm7   # B chunk 1 * x chunk 1
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $8, %rdi
        cmpq    %rax, %rdi
        jl      .Lv8

        # ---- scalar tail: remaining 0..7 elements ----------------------
.Ltail:
        cmpq    %r11, %rdi
        jge     .Lred

.Lts:
        vmovsd  (%r8,%rdi,8),   %xmm8
        vmulsd  (%rsi,%rdi,8),  %xmm8, %xmm9
        vaddsd  %xmm9, %xmm10, %xmm10          # accumulates into xmm10 only
        vmulsd  (%rdx,%rdi,8),  %xmm8, %xmm9
        vaddsd  %xmm9, %xmm11, %xmm11          # accumulates into xmm11 only
        incq    %rdi
        cmpq    %r11, %rdi
        jl      .Lts

        # ---- horizontal reductions ------------------------------------
.Lred:
        # sum_A -> xmm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm10, %xmm0, %xmm0           # + scalar tail of A

        # sum_B -> xmm2
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm11, %xmm2, %xmm2           # + scalar tail of B

        # ---- row output -----------------------------------------------
        vmovsd  %xmm0, (%rcx)                  # tmp[i] = sum_A
        vmulsd  %xmm12, %xmm0, %xmm0           # alpha * sum_A
        vmulsd  %xmm13, %xmm2, %xmm2           # beta  * sum_B
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)                   # y[i]

        # ---- next row -------------------------------------------------
        addq    $8, %rcx                       # tmp++
        addq    $8, %r9                        # y++
        leaq    (%rsi,%r11,8), %rsi            # A += n
        leaq    (%rdx,%r11,8), %rdx            # B += n
        decq    %r10
        jnz     .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
