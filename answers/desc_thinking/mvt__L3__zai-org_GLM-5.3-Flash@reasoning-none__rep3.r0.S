# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Computes (PolyBench-style kernel):
#   for (i = 0; i < n; i++)
#     for (j = 0; j < n; j++) {
#       x1[i] += A[i*n + j] * y_1[j];
#       x2[i] += A[i*n + j] * y_2[j];
#     }
#
# A is n x n row-major.  Uses AVX (no FMA, no AVX-512).
#
# Register usage:
#   %rdi  row counter (n -> 0)
#   %rsi  current &x1[i],   %rdx  current &x2[i]
#   %rcx  y_1 base,         %r8   y_2 base
#   %r9   current row base of A     (advances by n*8 bytes per row)
#   %r10  byte offset j*8 within the row
#   %r11  n*8 (bytes per row, constant)
#   %rax  block counter
#   %ymm0/%ymm5  x1 dot-product accumulators (two independent chains)
#   %ymm1/%ymm6  x2 dot-product accumulators
#   %ymm2 = A vector, %ymm3/%ymm4 = y_1/y_2 vectors

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 5
mvt:
# args: %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
        testq   %rdi, %rdi
        je      .Lquit
        leaq    0(,%rdi,8), %r11        # %r11 = n*8 = bytes per row of A

.Louter:                                # ================= one row i =========
        vpxor   %ymm0, %ymm0, %ymm0     # x1 accumulator, part A
        vpxor   %ymm1, %ymm1, %ymm1     # x2 accumulator, part A
        vpxor   %ymm5, %ymm5, %ymm5     # x1 accumulator, part B
        vpxor   %ymm6, %ymm6, %ymm6     # x2 accumulator, part B
        xorl    %r10d, %r10d            # %r10 = j*8
        movq    %r11, %rax
        shrq    $5, %rax                # number of 4-double blocks = n/4
        testb   $1, %al
        je      .Lpairprep

# ---- peel: handle one 4-double block when the block count is odd ----
        vmovupd (%r9,%r10), %ymm2       # A[i][j .. j+3]
        vmovupd (%rcx,%r10), %ymm3      # y_1[j .. j+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # A * y_1
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%r8,%r10), %ymm4       # y_2[j .. j+3]
        vmulpd  %ymm2, %ymm4, %ymm4     # A * y_2
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $32, %r10

.Lpairprep:
        shrq    $1, %rax                # number of block pairs
        je      .Ltail
        .p2align 4
.Lpair:                                 # ---- 8 doubles per iteration ----
        vmovupd (%r9,%r10), %ymm2       # A[i][j .. j+3]
        vmovupd (%rcx,%r10), %ymm3      # y_1[j .. j+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # A * y_1
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%r8,%r10), %ymm4       # y_2[j .. j+3]
        vmulpd  %ymm2, %ymm4, %ymm4     # A * y_2
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 32(%r9,%r10), %ymm2     # next A block
        vmovupd 32(%rcx,%r10), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd 32(%r8,%r10), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm6, %ymm6

        addq    $64, %r10
        decq    %rax
        jne     .Lpair

.Ltail:                                 # ---- remaining n%4 doubles, scalar ---
        cmpq    %r11, %r10
        jae     .Lrowdone
        .p2align 4
.Lscalar:
        vmovsd  (%r9,%r10), %xmm2       # a = A[i][j]
        vmulsd  (%rcx,%r10), %xmm2, %xmm3   # a * y_1[j]
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  (%r8,%r10), %xmm2, %xmm3   # a * y_2[j]
        vaddsd  %xmm3, %xmm1, %xmm1
        addq    $8, %r10
        cmpq    %r11, %r10
        jb      .Lscalar

.Lrowdone:                              # ---- finish the row ------------------
        vaddpd  %ymm5, %ymm0, %ymm0     # merge x1 partial accumulators
        vaddpd  %ymm6, %ymm1, %ymm1     # merge x2 partial accumulators
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0     # {s0+s2, s1+s3}
        vpermilpd $1, %xmm0, %xmm3      # {s1+s3, s0+s2}
        vaddsd  %xmm3, %xmm0, %xmm0     # full dot product (x1 row)
        vaddsd  (%rsi), %xmm0, %xmm0    # add original x1[i]
        vmovsd  %xmm0, (%rsi)           # store x1[i]

        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1     # full dot product (x2 row)
        vaddsd  (%rdx), %xmm1, %xmm1    # add original x2[i]
        vmovsd  %xmm1, (%rdx)           # store x2[i]

        addq    $8, %rsi                # next x1 element
        addq    $8, %rdx                # next x2 element
        addq    %r11, %r9               # advance to next row of A
        decq    %rdi
        jne     .Louter

.Lquit:
        vzeroupper
        ret
        .size   mvt, .-mvt
