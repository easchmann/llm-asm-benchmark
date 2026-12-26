#
#  void jacobi2d(long tsteps, long n, double *A, double *B);
#
#  A and B are n x n row-major double matrices, element (i,j) at index i*n+j.
#  Repeated tsteps times:
#      B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
#      A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1) + B[i-1][j] + B[i+1][j])
#  for 1 <= i,j <= n-2.  Border rows/columns of both matrices are never
#  written and never modified.
#
#  Register usage:
#      r15 = tsteps        r12 = n            r13 = A            r14 = B
#      rbp = 8*n  (row stride in bytes)       xmm7 = {0.2, 0.2}
#      SWEEP:
#          r8  = pointer to row i-1 (up)     at column 1   (value + 8)
#          r9  = pointer to row i   (centre) at column 1   (value + 8)
#          r10 = pointer to row i+1 (down)   at column 1   (value + 8)
#          r11 = pointer to dst row i        at column 1   (value + 8)
#          rax = number of interior rows left
#          rbx = number of interior columns left
#
#  Pointers are kept *offset* to column 1, so -8(%r9) is the left neighbour
#  of the point at (%r9) and 8(%r9) is its right neighbour.  Two interior
#  points per iteration are processed with SSE2 (unaligned accesses), a
#  scalar epilogue handles the remaining odd point.
#

        .text

# ------------------------------------------------------------------ #
#  SWEEP id, src, dst :
#      dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
#                      + src[i-1][j] + src[i+1][j])  for 1<=i,j<=n-2
#  src and dst are any two distinct registers (r13/r14).
# ------------------------------------------------------------------ #
        .macro  SWEEP   id, src, dst

        leaq    8(\src, %rbp), %r9            # centre row (row i),  col 1
        leaq    8(\src), %r8                  # up    row (row i-1), col 1
        leaq    (\r9, %rbp), %r10             # down  row (row i+1), col 1
        leaq    8(\dst, %rbp), %r11           # dst   row i,         col 1

        movq    %r12, %rax
        subq    $2, %rax                      # interior rows = n-2
        jz      .Lsw_done\id                  # (n>=3 so this never fires)

.Lsw_row\id:
        movq    %r12, %rbx
        subq    $2, %rbx                      # interior columns = n-2

        cmpq    $2, %rbx
        jb      .Lsw_tail\id                  # fewer than 2 columns -> scalar

        # ---------------- two interior points per iteration ----------
.Lsw_vec\id:
        movupd   0(%r9), %xmm0                # centre : s[i][j]  , s[i][j+1]
        movupd  -8(%r9), %xmm1                # left   : s[i][j-1], s[i][j]
        addpd   %xmm1, %xmm0
        movupd   8(%r9), %xmm1                # right  : s[i][j+1], s[i][j+2]
        addpd   %xmm1, %xmm0
        movupd   0(%r8), %xmm1                # up     : s[i-1][j], s[i-1][j+1]
        addpd   %xmm1, %xmm0
        movupd   0(%r10), %xmm1               # down   : s[i+1][j], s[i+1][j+1]
        addpd   %xmm1, %xmm0
        mulpd   %xmm7, %xmm0                  # * 0.2
        movupd  %xmm0, (%r11)                 # store d[i][j], d[i][j+1]

        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rbx
        cmpq    $2, %rbx
        jae     .Lsw_vec\id

        # ---------------- scalar tail (0 or 1 extra point) -----------
.Lsw_tail\id:
        testq   %rbx, %rbx
        jz      .Lsw_next\id
        movsd    0(%r9), %xmm0
        addsd  -8(%r9), %xmm0
        addsd   8(%r9), %xmm0
        addsd  0(%r8),  %xmm0
        addsd  0(%r10), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, (%r11)

.Lsw_next\id:
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %r11
        decq    %rax
        jnz     .Lsw_row\id

.Lsw_done\id:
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

        movq    %rdi, %r15                    # tsteps
        movq    %rsi, %r12                    # n
        movq    %rdx, %r13                    # A
        movq    %rcx, %r14                    # B

        cmpq    $3, %r12                      # n < 3 -> no interior points
        jl      .Lret
        cmpq    $1, %r15                      # tsteps < 1 -> nothing to do
        jl      .Lret

        leaq    (,%r12,8), %rbp               # row stride = 8*n

        # xmm7 = {0.2, 0.2}
        movsd   .Lc02(%rip), %xmm7
        unpcklpd %xmm7, %xmm7

.Lsolve:
        SWEEP   1, %r13, %r14                 # B <- A
        SWEEP   2, %r14, %r13                 # A <- B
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
