# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   for i in 0..n-1:
#     x1[i] += sum_j A[i*n + j] * y_1[j]    (A   * y_1)
#     x2[i] += sum_j A[j*n + i] * y_2[j]    (A^T * y_2)
#
# A is n x n row-major, so row i of A is contiguous while column i of
# A has stride 8*n bytes.  x1 and x2 are accumulated ("adds to their
# initial values").
#
# Argument registers (System V):
#   %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
#
# Structure:
#   Pass 1 (x1): dot product of row i of A with y_1, vectorized over j
#                with 4-double blocks, scalar remainder, horizontal
#                reduction, added into x1[i].
#   Pass 2 (x2): for each block of 4 output elements x2[c..c+3], walk
#                down the rows of A; A[j][c..c+3] is contiguous in
#                memory, multiply by broadcast y_2[j] and accumulate,
#                then add the 4-wide result into x2[c..c+3].
#                Remaining n%4 columns are done with a scalar loop.
#
# Integer registers: %r11 = 8*n (row stride), %r10 = row/column base
# of A, %rsi/%rdx walk x1/x2, %rax/%rsi/%rdi loop counters, %rbx
# vector-part byte bound (pushed/popped), %rcx pass-2 counters.
# Vector: %ymm0 accumulator, %ymm1/%ymm2/%ymm3 temporaries.

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 5
mvt:
        testq   %rdi, %rdi
        je      .Lquit
        pushq   %rbx
        leaq    0(,%rdi,8), %r11        # %r11 = 8*n = row stride in bytes

# ============================ pass 1: x1 ================================
        movq    %r9, %r10               # %r10 = &A[i][0] (row base)
        movq    %r11, %rbx
        andq    $-32, %rbx              # byte length of full 4-double blocks
.Lx1row:
        vpxor   %ymm0, %ymm0, %ymm0     # row dot-product accumulator
        xorl    %eax, %eax              # %rax = j*8
        cmpq    %rbx, %rax
        jae     .Lx1tail
        .p2align 4
.Lx1vec:                                # ---- 4 doubles per iteration ----
        vmovupd (%r10,%rax), %ymm1      # A[i][j .. j+3]
        vmovupd (%rcx,%rax), %ymm2      # y_1[j .. j+3]
        vmulpd  %ymm2, %ymm1, %ymm1     # A * y_1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rax
        cmpq    %rbx, %rax
        jb      .Lx1vec
.Lx1tail:                               # remaining n%4 elements
        cmpq    %r11, %rax
        jae     .Lx1store
.Lx1scl:
        vmovsd  (%r10,%rax), %xmm1      # a = A[i][j]
        vmulsd  (%rcx,%rax), %xmm1, %xmm1   # a * y_1[j]
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Lx1scl
.Lx1store:                              # horizontal sum of the 4 lanes
        vextractf128 $1, %ymm0, %xmm2   # {s2, s3}
        vaddpd  %xmm2, %xmm0, %xmm0     # {s0+s2, s1+s3}
        vpermilpd $1, %xmm0, %xmm2      # {s1+s3, s0+s2}
        vaddsd  %xmm2, %xmm0, %xmm0     # full dot product
        vaddsd  (%rsi), %xmm0, %xmm0    # += x1[i]
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi                # next x1 element
        addq    %r11, %r10              # next row of A
        decq    %rdi
        jne     .Lx1row

# ============================ pass 2: x2 ================================
        movq    %r11, %rcx
        shrq    $3, %rcx
        shrq    $2, %rcx                # %rcx = n/4 column blocks
        movq    %r9, %r10               # %r10 = &A[0][c] (column base)
        testq   %rcx, %rcx
        je      .Lx2tcheck
        .p2align 4
.Lx2block:
        vpxor   %ymm0, %ymm0, %ymm0     # block accumulator
        xorl    %eax, %eax              # %rax = j*8     (index into y_2)
        xorl    %esi, %esi              # %rsi = j*8*n   (row offset in A)
        movq    %r11, %rdi
        shrq    $3, %rdi                # %rdi = n
.Lx2j:
        vbroadcastsd (%r8,%rax), %ymm1  # y_2[j]
        vmovupd (%r10,%rsi), %ymm2      # A[j][c .. c+3] (contiguous)
        vmulpd  %ymm2, %ymm1, %ymm1     # A[j][c..c+3] * y_2[j]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %r11, %rsi              # next row of A
        addq    $8, %rax                # next y_2 element
        decq    %rdi
        jne     .Lx2j
        vmovupd (%rdx), %ymm3           # x2[c .. c+3] current values
        vaddpd  %ymm0, %ymm3, %ymm3     # += column dot products
        vmovupd %ymm3, (%rdx)
        addq    $32, %rdx               # next x2 block
        addq    $32, %r10               # next column group base
        decq    %rcx
        jne     .Lx2block
.Lx2tcheck:
        movq    %r11, %rcx
        andq    $24, %rcx
        shrq    $3, %rcx                # %rcx = n % 4 remaining columns
        testq   %rcx, %rcx
        je      .Ldone
        .p2align 4
.Lx2tcol:                               # one scalar column at a time
        vpxor   %xmm0, %xmm0, %xmm0
        xorl    %eax, %eax
        xorl    %esi, %esi
        movq    %r11, %rdi
        shrq    $3, %rdi
.Lx2tj:
        vmovsd  (%r10,%rsi), %xmm1      # a = A[j][c]
        vmulsd  (%r8,%rax), %xmm1, %xmm1    # a * y_2[j]
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r11, %rsi
        addq    $8, %rax
        decq    %rdi
        jne     .Lx2tj
        vaddsd  (%rdx), %xmm0, %xmm0    # x2[c] += sum
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %r10
        decq    %rcx
        jne     .Lx2tcol
.Ldone:
        popq    %rbx
.Lquit:
        vzeroupper
        ret
        .size   mvt, .-mvt
