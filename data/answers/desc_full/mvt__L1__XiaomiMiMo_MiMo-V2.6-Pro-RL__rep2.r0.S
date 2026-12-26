# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A);
#
#   x1[i] += sum_j A[i*n+j] * y_1[j]        (rows of A)
#   x2[i] += sum_j A[j*n+i] * y_2[j]        (columns of A)
#
# System V AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
#
# Register map
#   rdi  = n (live for the whole function)
#   r12  = x1            (clobbered as a scratch in pass 2)
#   r13  = x2
#   r14  = A
#   r15  = current y vector (y_1 in pass 1, y_2 in pass 2)
#   r11  = row stride in bytes = n*8 (pass 2)
#   rbx/r8/r9/r10/rax/rcx/rsi/rdx = scratch / pointers
#
# Pass 1 streams the rows of A and evaluates each dot product with AVX
# (4 doubles per vector, two accumulators), so every element of A is read
# exactly once.
#
# Pass 2 walks the matrix in row tiles of 8 rows; for each tile and each
# block of 4 columns the tile is reduced into a vector accumulator which is
# then added into x2.  This keeps the whole tile in L1/L2 while the column
# blocks are visited, so A is again read exactly once from memory.

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r12              /* x1 */
        movq    %rdx, %r13              /* x2 */
        movq    %r9,  %r14              /* A  */
        movq    %rcx, %r15              /* y = y_1 */

        testq   %rdi, %rdi
        jle     .Ldone

# -------------------------------------------------------------------------
# Pass 1:  x1[i] += dot(A[i][:], y_1[:])
# -------------------------------------------------------------------------
        xorq    %r10, %r10              /* i = 0 */
.Lrow:
        cmpq    %rdi, %r10
        jge     .Lpass2

        movq    %r10, %rax
        imulq   %rdi, %rax              /* i*n */
        leaq    (%r14,%rax,8), %rbx     /* &A[i][0], moving */
        leaq    (%rbx,%rdi,8), %rcx     /* end of row */
        movq    %r15, %rsi              /* &y_1[0], moving */

        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator, elements 0..3 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator, elements 4..7 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar tail accumulator */

        /* 8 elements per iteration */
.Lrow8:
        movq    %rcx, %rdx
        subq    %rbx, %rdx              /* bytes left in the row */
        cmpq    $64, %rdx
        jb      .Lrow4
        vmovupd (%rbx), %ymm2
        vmovupd 32(%rbx), %ymm3
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rbx
        addq    $64, %rsi
        jmp     .Lrow8

        /* 4 elements */
.Lrow4:
        cmpq    $32, %rdx
        jb      .Lrow_tail
        vmovupd (%rbx), %ymm2
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rbx
        addq    $32, %rsi

        /* 1..3 elements left (at most 3x n work) */
.Lrow_tail:
        cmpq    %rcx, %rbx
        jae     .Lrow_reduce
        vmovsd  (%rbx), %xmm2
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    $8, %rbx
        addq    $8, %rsi
        jmp     .Lrow_tail

        /* horizontal sum and update of x1[i] */
.Lrow_reduce:
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm6, %xmm0, %xmm0     /* tail sum lives in lane 0 */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r12,%r10,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%r10,8)
        incq    %r10
        jmp     .Lrow

# -------------------------------------------------------------------------
# Pass 2:  x2[i] += sum_j A[j][i] * y_2[j]      (tiled over rows)
# -------------------------------------------------------------------------
.Lpass2:
        movq    %r8, %r15               /* y = y_2 */
        movq    %rdi, %r11
        shlq    $3, %r11                /* row stride in bytes */

        xorq    %r12, %r12              /* j0 = first row of the tile */
.Ltile:
        cmpq    %rdi, %r12
        jge     .Ldone

        movq    %rdi, %rbx              /* rows in this tile = min(8, n-j0) */
        subq    %r12, %rbx
        cmpq    $8, %rbx
        jbe     .Ltile_start
        movq    $8, %rbx
.Ltile_start:
        movq    %r12, %r8
        imulq   %r11, %r8
        addq    %r14, %r8               /* &A[j0][0] */
        leaq    (%r15,%r12,8), %r9      /* &y_2[j0] */

        xorq    %r10, %r10              /* i0 = first column of the block */
.Lblock:
        movq    %rdi, %rax
        subq    %r10, %rax              /* columns left */
        cmpq    $4, %rax
        jb      .Ltail_cols

        leaq    (%r8,%r10,8), %rax      /* &A[j0][i0], moving down rows */
        movq    %r9, %rsi               /* &y_2[j0], moving */
        movq    %rbx, %rcx              /* rows left in the tile */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

        /* two matrix rows per iteration, 4 columns wide */
.Lrows2:
        cmpq    $2, %rcx
        jb      .Lrows1
        vmovupd (%rax), %ymm2
        vmovupd (%rax,%r11), %ymm3
        vbroadcastsd (%rsi), %ymm4
        vbroadcastsd 8(%rsi), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        leaq    (%rax,%r11,2), %rax
        addq    $16, %rsi
        subq    $2, %rcx
        jmp     .Lrows2

.Lrows1:
        testq   %rcx, %rcx
        jz      .Lacc
        vmovupd (%rax), %ymm2
        vbroadcastsd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

.Lacc:
        vaddpd  %ymm1, %ymm0, %ymm0
        leaq    (%r13,%r10,8), %rax     /* &x2[i0] */
        vmovupd (%rax), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $4, %r10
        jmp     .Lblock

        /* remaining 1..3 columns of the tile */
.Ltail_cols:
        cmpq    %rdi, %r10
        jge     .Lnext_tile
        leaq    (%r8,%r10,8), %rax      /* &A[j0][i] */
        movq    %r9, %rsi               /* &y_2[j0] */
        movq    %rbx, %rcx              /* rows left in the tile */
        vxorpd  %xmm0, %xmm0, %xmm0
.Ltail_rows:
        testq   %rcx, %rcx
        jz      .Ltail_acc
        vmovsd  (%rax), %xmm2
        vmulsd  (%rsi), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r11, %rax
        addq    $8, %rsi
        decq    %rcx
        jmp     .Ltail_rows
.Ltail_acc:
        vmovsd  (%r13,%r10,8), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%r10,8)
        incq    %r10
        jmp     .Ltail_cols

.Lnext_tile:
        addq    $8, %r12
        jmp     .Ltile

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mvt, .-mvt
