#
#  void jacobi2d(long tsteps, long n, double *A, double *B);
#
#  A and B are n x n double matrices in row-major order, element (i, j) is at
#  index i*n + j.  Each time step performs two full sweeps of the five point
#  stencil
#
#      B[i][j] = 0.2 * ( A[i][j] + A[i][j-1] + A[i][j+1]
#                                      + A[i-1][j] + A[i+1][j] )
#      A[i][j] = 0.2 * ( B[i][j] + B[i][j-1] + B[i][j+1]
#                                      + B[i-1][j] + B[i+1][j] )
#
#  for the interior 1 <= i, j <= n-2.  The border rows and columns of both
#  matrices keep their initial boundary values and are never written.  n is
#  at least 3, tsteps at least 1.
#
#  Registers
#    r15 : tsteps          r12 : n            rbp : 8*n (row stride, bytes)
#    r13 : A               r14 : B            xmm7 : {0.2, 0.2}
#    rsi : source base     rdi : dest base    rcx : sweeps left in this step
#    r8  : src row i-1     r9 : src row i     r10 : src row i+1
#    r11 : dst row i       rax : rows left    rbx : columns left
#    rdx : step from the end of a processed row to column 1 of the next row
#
#  The row pointers are kept one column ahead of the data, so -8(p) is the
#  left neighbour and 8(p) the right neighbour of the element at (p).  Two
#  interior columns are computed per SSE2 pass; a scalar epilogue handles one
#  odd leftover column.  Each 2 column pair advances the walkers by 16 bytes,
#  i.e. a whole row advances them by 8*((n-2) & ~1) bytes, so moving to the
#  next row must add stride - 8*((n-2) & ~1) bytes; otherwise the row
#  pointers would drift right by one column pair per row.  Reads only reach
#  rows i-1..i+1 and columns j-1..n-1, writes stay inside the interior, so
#  both matrices are touched strictly within their own bounds.
#

        .text

        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # tsteps
        movq    %rsi, %r12              # n
        movq    %rdx, %r13              # A
        movq    %rcx, %r14              # B

        cmpq    $3, %r12                # n < 3  -> no interior points
        jl      .Lret
        cmpq    $1, %r15                # tsteps < 1 -> nothing to do
        jl      .Lret

        leaq    (,%r12,8), %rbp         # row stride in bytes

        movsd   .Lc02(%rip), %xmm7
        unpcklpd %xmm7, %xmm7           # xmm7 = {0.2, 0.2}

        # rdx = stride - 8*((n-2) & ~1): distance from the pointer position
        # reached at the end of a row back to column 1 of the next row.
        movq    %r12, %rdx
        subq    $2, %rdx                # interior columns
        andq    $-2, %rdx               # drop the possible odd leftover
        shlq    $3, %rdx                # bytes eaten by the vector passes
        negq    %rdx
        addq    %rbp, %rdx              # rdx = stride - colbytes

        .p2align 4
.Lsolve:
        movq    %r13, %rsi              # pass 1 of the step: A -> B
        movq    %r14, %rdi
        movl    $2, %ecx                # two sweeps per time step

.Lsweep:
        leaq    8(%rsi,%rbp), %r9       # src row i,   column 1
        leaq    8(%rsi), %r8            # src row i-1, column 1
        leaq    (%r9,%rbp), %r10        # src row i+1, column 1
        leaq    8(%rdi,%rbp), %r11      # dst row i,   column 1

        movq    %r12, %rax
        subq    $2, %rax                # interior rows = n-2

        .p2align 4
.Lrow:
        movq    %r12, %rbx
        subq    $2, %rbx                # interior columns = n-2
        cmpq    $2, %rbx
        jb      .Ltail

        .p2align 4
.Lvec:
        movupd  (%r9), %xmm0            # s[i][j]    , s[i][j+1]
        movupd  -8(%r9), %xmm1          # s[i][j-1]  , s[i][j]
        addpd   %xmm1, %xmm0
        movupd  8(%r9), %xmm1           # s[i][j+1]  , s[i][j+2]
        addpd   %xmm1, %xmm0
        movupd  (%r8), %xmm1            # s[i-1][j]  , s[i-1][j+1]
        addpd   %xmm1, %xmm0
        movupd  (%r10), %xmm1           # s[i+1][j]  , s[i+1][j+1]
        addpd   %xmm1, %xmm0
        mulpd   %xmm7, %xmm0            # * 0.2
        movupd  %xmm0, (%r11)           # d[i][j]    , d[i][j+1]

        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rbx
        cmpq    $2, %rbx
        jae     .Lvec

.Ltail:
        testq   %rbx, %rbx
        jz      .Lnext
        movsd   (%r9), %xmm0            # s[i][j]
        addsd   -8(%r9), %xmm0          # s[i][j-1]
        addsd   8(%r9), %xmm0           # s[i][j+1]
        addsd   (%r8), %xmm0            # s[i-1][j]
        addsd   (%r10), %xmm0           # s[i+1][j]
        mulsd   %xmm7, %xmm0            # * 0.2
        movsd   %xmm0, (%r11)           # d[i][j]

.Lnext:
        # the walkers ended up at column 1 + 8*((n-2) & ~1)/8 of this row;
        # adding rdx brings them to column 1 of the next row again.
        addq    %rdx, %r8
        addq    %rdx, %r9
        addq    %rdx, %r10
        addq    %rdx, %r11
        decq    %rax
        jnz     .Lrow

        # second sweep of the same time step: swap source and destination
        xchgq   %rsi, %rdi
        decl    %ecx
        jnz     .Lsweep

        decq    %r15
        jnz     .Lsolve

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.Lc02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
