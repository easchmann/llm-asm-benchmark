# =============================================================================
#  y = alpha * A * x + beta * B * x
#
#  void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y);
#
#  A and B are n x n matrices in row-major order (element (i,j) at i*n + j),
#  tmp/x/y have n elements.  tmp is scratch only and is therefore not touched.
#
#  System V AMD64 ABI registers:
#       n      %rdi        alpha  %xmm0        beta  %xmm1
#       A      %rsi        B      %rdx
#       tmp    %rcx        x      %r8          y     %r9
#
#  Registers used inside the loops:
#       %rcx   rows still to do
#       %r11   row stride in bytes = 8*n
#       %rsi   pointer to the current row of A   (advanced by 8*n)
#       %rdx   pointer to the current row of B   (advanced by 8*n)
#       %r8    base of x (never moved)           %r9  current element of y
#       %r10   byte offset inside the current row
#       %rax   byte limit for the 16-wide loop   ( 8*n & ~127 )
#       %rdi   byte limit for the 4-wide loop    ( 8*n & ~31  )
#       %ymm2..%ymm5   A dot-product accumulators
#       %ymm8..%ymm11  B dot-product accumulators
#       %xmm12,%xmm13  scalar tail accumulators (A resp. B)
#       %ymm6,%ymm7    temporaries
# =============================================================================

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %rcx              # rows left = n
        shl     $3, %rdi                # %rdi = 8*n
        mov     %rdi, %r11              # row stride in bytes
        mov     %rdi, %rax
        and     $-128, %rax             # %rax = 8*n & ~127  (16 doubles)
        and     $-32, %rdi              # %rdi = 8*n & ~31   (4 doubles)

        .p2align 4
.Lrow:
        vpxor   %ymm2, %ymm2, %ymm2     # clear A accumulators
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm8, %ymm8, %ymm8     # clear B accumulators
        vpxor   %ymm9, %ymm9, %ymm9
        vpxor   %ymm10, %ymm10, %ymm10
        vpxor   %ymm11, %ymm11, %ymm11
        vpxor   %xmm12, %xmm12, %xmm12  # clear scalar tail accumulators
        vpxor   %xmm13, %xmm13, %xmm13

        xor     %r10, %r10              # byte offset inside the row

        # ---------------- 16 elements per iteration ----------------------
        .p2align 4
.Lbig:
        cmp     %rax, %r10
        jae     .Lmid

        vmovupd 0(%r8,%r10,1), %ymm6            # x[0:4]
        vmulpd  0(%rsi,%r10,1), %ymm6, %ymm7    # A[0:4]*x[0:4]
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  0(%rdx,%r10,1), %ymm6, %ymm7    # B[0:4]*x[0:4]
        vaddpd  %ymm7, %ymm8, %ymm8

        vmovupd 32(%r8,%r10,1), %ymm6           # x[4:8]
        vmulpd  32(%rsi,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  32(%rdx,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm9, %ymm9

        vmovupd 64(%r8,%r10,1), %ymm6           # x[8:12]
        vmulpd  64(%rsi,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vmulpd  64(%rdx,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm10, %ymm10

        vmovupd 96(%r8,%r10,1), %ymm6           # x[12:16]
        vmulpd  96(%rsi,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        vmulpd  96(%rdx,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm11, %ymm11

        add     $128, %r10
        jmp     .Lbig

        # ---------------- 4 elements per iteration -----------------------
        .p2align 4
.Lmid:
        cmp     %rdi, %r10
        jae     .Lscal

        vmovupd 0(%r8,%r10,1), %ymm6            # x[k:k+4]
        vmulpd  0(%rsi,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  0(%rdx,%r10,1), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm8, %ymm8

        add     $32, %r10
        jmp     .Lmid

        # ---------------- up to 3 leftover elements ---------------------
        .p2align 4
.Lscal:
        cmp     %r11, %r10
        jae     .Lreduce

        vmovsd  0(%r8,%r10,1), %xmm6            # x[k]
        vmulsd  0(%rsi,%r10,1), %xmm6, %xmm7    # A[i,k]*x[k]
        vaddsd  %xmm7, %xmm12, %xmm12
        vmulsd  0(%rdx,%r10,1), %xmm6, %xmm7    # B[i,k]*x[k]
        vaddsd  %xmm7, %xmm13, %xmm13

        add     $8, %r10
        jmp     .Lscal

        # --------- reduce the accumulators and form y[i] -----------------
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2            # %xmm2 = (A*x)[i]

        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm6
        vaddpd  %xmm6, %xmm8, %xmm8
        vhaddpd %xmm8, %xmm8, %xmm8
        vaddsd  %xmm13, %xmm8, %xmm8            # %xmm8 = (B*x)[i]

        vmulsd  %xmm0, %xmm2, %xmm6             # alpha * (A*x)[i]
        vmulsd  %xmm1, %xmm8, %xmm7             # beta  * (B*x)[i]
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9)                    # y[i]

        add     $8, %r9
        add     %r11, %rsi
        add     %r11, %rdx
        sub     $1, %rcx
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
