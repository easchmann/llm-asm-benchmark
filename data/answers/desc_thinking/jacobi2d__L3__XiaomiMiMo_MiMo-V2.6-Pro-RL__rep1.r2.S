#
#  void jacobi2d(long tsteps, long n, double *A, double *B);
#
#  A and B are n x n double matrices in row-major order: element (i, j) is at
#  index i*n + j.  Each of the tsteps time steps first updates the interior
#  of B from A
#
#      B[i][j] = 0.2 * ( A[i][j] + A[i][j-1] + A[i][j+1]
#                                    + A[i-1][j] + A[i+1][j] )
#
#  and then the interior of A from B with the same formula.  Border rows and
#  columns of both matrices are never written (1 <= i, j <= n-2).
#
#  Registers:
#    r15 : tsteps          r12 : n            rbp : 8*n (row stride, bytes)
#    r13 : A               r14 : B            xmm7 : {0.2, 0.2}
#    rsi : source base     rdi : dest base    ecx : pass counter (2 per step)
#    r8  : src row i-1     r9 : src row i     r10  : src row i+1
#    r11 : dst row i       rax: rows left     rbx  : columns left
#
#  The row pointers are kept offset by one column, so -8(r) is the left
#  neighbour and 8(r) the right neighbour of the element at (r).  Two
#  interior columns are processed per SSE2 iteration; a scalar epilogue
#  handles a single odd leftover column.  Reads only reach columns j-1 ..
#  j+2 and rows i-1 .. i+1, both inside the matrices; writes stay inside the
#  interior, so the border is untouched.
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
        unpcklpd %xmm7, %xmm7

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
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %r11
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
