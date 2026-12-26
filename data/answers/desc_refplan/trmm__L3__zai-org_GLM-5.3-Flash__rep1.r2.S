# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B = alpha * (A^T * B), with A unit lower triangular (diagonal taken
# as 1, only strictly-lower entries A[k][i], k > i, are read).
# Row-major, done in place on B: rows are processed top to bottom, and
# row i only depends on rows k > i, which are still untouched.
#
# System V arguments:  m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx
#
# Register usage:
#   r9  = row index i              r8  = B + 8*n*i   (row i of B)
#   r11 = row index k              r10 = row k of B (advanced by one
#                                      B row at the bottom of each k
#                                      iteration -- it must NOT be
#                                      recomputed from r8, which is
#                                      what the previous version got
#                                      wrong: it always read row i+1)
#   rax = &A[k][i], advances by 8*m bytes per k
#   rbx = column index j
#   r12 = n & ~3   (number of columns done with 4-wide vectors)
#   ymm1 = alpha broadcast, ymm2 = A[k][i] broadcast, ymm3/ymm4 temps

    .text
    .globl trmm
trmm:
    push %rbx
    push %r12

    mov  %rsi, %r12
    and  $-4,  %r12                 # r12 = n & ~3 (vector column count)
    vbroadcastsd %xmm0, %ymm1       # ymm1 = alpha in all lanes
    xor  %r9d, %r9d                 # i = 0
    mov  %rcx, %r8                  # r8 = B row 0

.Louter:
    # ---- k loop over rows k = i+1 .. m-1 -------------------------------
    mov  %r9,  %r11
    inc  %r11                       # k = i + 1
    cmp  %rdi, %r11
    jae  .Lscale                    # no k > i: row only needs scaling

    # rax = &A[(i+1)*m + i]
    mov  %r9,  %rax
    inc  %rax
    imul %rdi, %rax
    add  %r9,  %rax
    lea  (%rdx,%rax,8), %rax

    lea  (%r8,%rsi,8), %r10         # r10 = B row k (k = i+1)

.Lkloop:
    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i] in all lanes

    xor  %ebx, %ebx                 # j = 0; vector part while j < r12
    cmp  %r12, %rbx
    jae  .Ljsca
.Ljvec:
    vmovups (%r8,%rbx,8),  %ymm3
    vmulpd  (%r10,%rbx,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovups %ymm3, (%r8,%rbx,8)
    add  $4, %rbx
    cmp  %r12, %rbx
    jb   .Ljvec

.Ljsca:                             # scalar tail while j < n
    cmp  %rsi, %rbx
    jae  .Lknext
.Ljscl:
    vmovsd (%r8,%rbx,8),  %xmm3
    vmulsd (%r10,%rbx,8), %xmm2, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc  %rbx
    cmp  %rsi, %rbx
    jb   .Ljscl

.Lknext:
    lea  (%r10,%rsi,8), %r10        # B row k -> B row k+1
    lea  (%rax,%rdi,8), %rax        # A[k][i] -> A[k+1][i]
    inc  %r11
    cmp  %rdi, %r11
    jb   .Lkloop

.Lscale:
    # ---- scale row i by alpha ------------------------------------------
    xor  %ebx, %ebx                 # j = 0; vector part while j < r12
    cmp  %r12, %rbx
    jae  .Lssca
.Lsvec:
    vmulpd  (%r8,%rbx,8), %ymm1, %ymm3
    vmovups %ymm3, (%r8,%rbx,8)
    add  $4, %rbx
    cmp  %r12, %rbx
    jb   .Lsvec

.Lssca:                             # scalar tail while j < n
    cmp  %rsi, %rbx
    jae  .Lnextrow
.Lsscl:
    vmulsd (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc  %rbx
    cmp  %rsi, %rbx
    jb   .Lsscl

.Lnextrow:
    lea  (%r8,%rsi,8), %r8          # advance to row i+1 of B
    inc  %r9
    cmp  %rdi, %r9
    jb   .Louter

    pop  %r12
    pop  %rbx
    vzeroupper
    ret
