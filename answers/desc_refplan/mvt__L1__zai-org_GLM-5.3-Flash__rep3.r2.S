# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j] * y_1[j]
# x2[i] += sum_j A[j][i] * y_2[j]
#
# GNU as, AT&T syntax, System V AMD64. AVX only (256-bit), no AVX-512.
#
# Register usage:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = current row pointer of A (advances by 8*n bytes per row)
#   %r10 = row index i
#   %r11 = column index j
#   %rax = n & -4 (vectorizable column count)
#   %ymm2 = dot-product accumulator for x1 (4 lanes)
#   %ymm3 = y_2[i] broadcast to 4 lanes
#   %ymm4, %ymm5 = temporaries
#
# For each row i: the vector part j < n&-4 handles 4 columns at a time,
# the scalar part handles the tail columns (or everything when n < 4).
# x2 is updated in place per row, exactly once per (i, j).

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # %rax = n & -4
        movq    %rdi, %rax
        andq    $-4, %rax

        # i = 0 ; %r9 already holds A
        xorq    %r10, %r10

.Lrow_loop:
        # %ymm2 = 0 : dot product accumulator for row i
        vxorpd  %ymm2, %ymm2, %ymm2

        # %ymm3 = broadcast of y_2[i]
        vbroadcastsd    (%r8,%r10,8), %ymm3

        # j = 0
        xorq    %r11, %r11

.Lvec_loop:
        cmpq    %rax, %r11
        jae     .Lscalar_loop

        # %ymm4 = A[i][j..j+3]
        vmovupd (%r9,%r11,8), %ymm4

        # x1 dot product: ymm2 += A[i][j..j+3] * y_1[j..j+3]
        vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        # x2 update: x2[j..j+3] += A[i][j..j+3] * y_2[i]
        vmulpd  %ymm3, %ymm4, %ymm5
        vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rdx,%r11,8)

        addq    $4, %r11
        jmp     .Lvec_loop

.Lscalar_loop:
        cmpq    %rdi, %r11
        jae     .Lreduce

        # a = A[i][j]
        vmovsd  (%r9,%r11,8), %xmm4

        # sum += A[i][j] * y_1[j]
        vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        # x2[j] += A[i][j] * y_2[i]
        vmulsd  %xmm3, %xmm4, %xmm5
        vaddsd  (%rdx,%r11,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rdx,%r11,8)

        incq    %r11
        jmp     .Lscalar_loop

.Lreduce:
        # horizontal sum of the 4 lanes of %ymm2:
        #   extract high pair -> [s2, s3]
        #   low  pair + high pair -> [s0+s2, s1+s3]
        #   one vhaddpd -> lane0 = (s0+s2) + (s1+s3) = total
        vextractf128    $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2

        # x1[i] += sum
        vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%r10,8)

        # advance row pointer by 8*n bytes
        leaq    (%r9,%rdi,8), %r9

        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow_loop

        vzeroupper
        ret
        .size   mvt, . - mvt
