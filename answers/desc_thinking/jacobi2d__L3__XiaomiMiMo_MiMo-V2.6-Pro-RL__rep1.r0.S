#
#  jacobi2d(tsteps, n, A, B)
#
#      void jacobi2d(long tsteps, long n, double *A, double *B);
#
#  A and B are n x n row-major double matrices.  Every interior point is
#  replaced by 0.2*(up + down + left + right + centre) taken from the other
#  matrix.  First B is updated from A, then A from B; this pair of sweeps is
#  repeated tsteps times.  Border rows/columns of both matrices are never
#  written.
#
#  RTL: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
#  Registers used:
#      r12 = n                     rbp = row stride in bytes (8*n)
#      r13 = A                     r14 = B
#      r15 = tsteps                xmm7 = 0.2 (both SIMD lanes)
#      r8  = up row pointer        r9  = centre row pointer
#      r10 = down row pointer      r11 = destination row pointer
#      rax = interior row counter  rbx = interior column counter
#
#  Only SSE2 (always present on x86-64) is used; all memory accesses are
#  unaligned, so no assumptions about alignment of A/B are made.
#

        .text

# ------------------------------------------------------------------ #
#  one sweep:  dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1] #
#                              + src[i-1][j] + src[i+1][j])           #
#  for 1 <= i,j <= n-2;  src/ dst are registers.                      #
# ------------------------------------------------------------------ #
        .macro  SWEEP  src, dst

        leaq    (\src, %rbp), %r9              # centre row  (row i)
        leaq    (%r9, %rbp), %r10              # down row    (row i+1)
        movq    \src, %r8                      # up row      (row i-1)
        leaq    (\dst, %rbp), %r11             # destination row (row i)

        movq    %r12, %rax
        subq    $2, %rax                       # interior rows = n-2
.Lsw_row\@:
        movq    %r12, %rbx
        subq    $2, %rbx                       # interior columns = n-2

        cmpq    $2, %rbx
        jb      .Lsw_tail\@                    # < 2 items -> scalar tail

        # ---- vector loop: two points per iteration ------------------
.Lsw_vec\@:
        movupd  -8(%r9), %xmm0                 # left   : s[i][j-1], s[i][j]
        movupd   0(%r9), %xmm1                 # centre : s[i][j]  , s[i][j+1]
        addpd   %xmm1, %xmm0
        movupd   8(%r9), %xmm1                 # right  : s[i][j+1], s[i][j+2]
        addpd   %xmm1, %xmm0
        movupd   0(%r8), %xmm1                 # up
        addpd   %xmm1, %xmm0
        movupd   0(%r10), %xmm1                # down
        addpd   %xmm1, %xmm0
        mulpd   %xmm7, %xmm0                   # * 0.2
        movupd  %xmm0, (%r11)

        addq    $16, %r9
        addq    $16, %r8
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rbx
        cmpq    $2, %rbx
        jae     .Lsw_vec\@

        # ---- scalar tail (0 or 1 extra point) ----------------------
.Lsw_tail\@:
        testq   %rbx, %rbx
        jz      .Lsw_next\@
        movsd   -8(%r9), %xmm0
        addsd    0(%r9), %xmm0
        addsd    8(%r9), %xmm0
        addsd   0(%r8),  %xmm0
        addsd   0(%r10), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, (%r11)

.Lsw_next\@:
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %r11
        decq    %rax
        jnz     .Lsw_row\@
        .endm

# ------------------------------------------------------------------ #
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

        movq    %rdi, %r15                     # tsteps
        movq    %rsi, %r12                     # n
        movq    %rdx, %r13                     # A
        movq    %rcx, %r14                     # B

        # nothing to do for tsteps < 1 or n < 3 (no interior points)
        cmpq    $1, %r15
        jl      .Lret
        cmpq    $3, %r12
        jl      .Lret

        # xmm7 = {0.2, 0.2}
        movsd   .Lc02(%rip), %xmm7
        unpcklpd %xmm7, %xmm7

        # row stride in bytes = 8*n
        leaq    (,%r12,8), %rbp

.Lsolve:
        SWEEP   %r13, %r14                     # B <- A
        SWEEP   %r14, %r13                     # A <- B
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
