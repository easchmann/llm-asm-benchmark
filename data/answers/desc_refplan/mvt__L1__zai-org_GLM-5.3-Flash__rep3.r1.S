# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[j] += sum_j A[j*n+i] * y_2[j]   (for each row i, the vector part adds
#                                     A[i][j]*y_2[i] into the accumulated
#                                     x2 contributions, applied once at end;
#                                     tail columns are updated immediately)
#
# GNU as, AT&T syntax, System V AMD64. AVX/AVX2 only, no AVX-512.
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
#   %ymm6 = accumulated x2 vector contributions over all rows

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # %rax = n & -4
        movq    %rdi, %rax
        andq    $-4, %rax

        # %ymm6 = 0 : accumulates sum_i A[i][j]*y_2[i] for j in [0, rax)
        vxorpd  %ymm6, %ymm6, %ymm6

        # i = 0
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

        # accumulate A[i][j..j+3] * y_1[j..j+3] into %ymm2
        vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        # accumulate A[i][j..j+3] * y_2[i] into the x2 accumulator
        vmulpd  %ymm3, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6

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
        # horizontal sum of the 4 lanes of %ymm2
        vextractf128    $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     # lane 0 = total sum

        # x1[i] += sum
        vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%r10,8)

        # advance row pointer by 8*n bytes
        leaq    (%r9,%rdi,8), %r9

        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow_loop

        # add the accumulated vector contributions to x2's initial values
        xorq    %r11, %r11
.Lx2_store:
        cmpq    %rax, %r11
        jae     .Ldone
        vmovupd (%rdx,%r11,8), %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%r11,8)
        addq    $4, %r11
        jmp     .Lx2_store

.Ldone:
        vzeroupper
        ret
        .size   mvt, . - mvt
