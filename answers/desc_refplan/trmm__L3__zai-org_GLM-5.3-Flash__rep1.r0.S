# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * (A^T * U) * B, where A is unit lower triangular
# (diagonal treated as 1, only strictly-lower entries A[k][i] with k > i
# are read).  Row-major, in-place on B.
#
# Register usage (System V):
#   rdi = m            rsi = n            rdx = A            rcx = B
#   xmm0 = alpha (scalar, preserved)
#   ymm1 = alpha broadcast
#   r8  = pointer to row i of B
#   r9  = row index i
#   r10 = pointer to row k of B
#   r11 = row index k
#   rax = pointer to A[k][i], advances by 8*m bytes per k
#   rbx = column index j
#   r12 = n & ~3  (number of columns handled with full ymm vectors)
#   ymm2 = broadcast of A[k][i], ymm3/ymm4 = temporaries

    .text
    .globl trmm
trmm:
    push %rbx
    push %r12

    mov  %rsi, %r12
    and  $-4,  %r12                 # r12 = n & ~3 (vector column count)
    vbroadcastss %xmm0, %ymm1       # ymm1 = alpha in all lanes
    xor  %r9d, %r9d                 # i = 0
    mov  %rcx, %r8                  # r8 = B row 0

.Louter:
    # ---- k loop over rows k = i+1 .. m-1 -------------------------------
    mov  %r9,  %r11
    inc  %r11                       # k = i + 1
    cmp  %rdi, %r11
    jae  .Lscale                    # no k > i: nothing to accumulate

    # rax = &A[(i+1)*m + i]
    mov  %r9,  %rax
    inc  %rax
    imul %rdi, %rax
    add  %r9,  %rax
    lea  (%rdx,%rax,8), %rax

.Lkloop:
    vbroadcastss (%rax), %ymm2      # ymm2 = A[k][i] in all lanes
    lea  (%r8,%rsi,8), %r10         # r10 = B row k (row i + n doubles)

    xor  %ebx, %ebx                 # j = 0, vector part j < r12
.Ljvec:
    vmovups (%r8,%rbx,8),  %ymm3
    vmulpd  (%r10,%rbx,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovups %ymm3, (%r8,%rbx,8)
    add  $4, %rbx
    cmp  %r12, %rbx
    jb   .Ljvec

.Ljsca:                             # scalar tail j = r12 .. n-1
    vmovsd (%r8,%rbx,8),  %xmm3
    vmulsd (%r10,%rbx,8), %xmm2, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc  %rbx
    cmp  %rsi, %rbx
    jb   .Ljsca

    lea  (%rax,%rdi,8), %rax        # next A element: A[k][i] -> A[k+1][i]
    inc  %r11
    cmp  %rdi, %r11
    jb   .Lkloop

    # ---- scale row i by alpha ------------------------------------------
.Lscale:
    xor  %ebx, %ebx                 # vector part j < r12
.Lsvec:
    vmulpd  (%r8,%rbx,8), %ymm1, %ymm3
    vmovups %ymm3, (%r8,%rbx,8)
    add  $4, %rbx
    cmp  %r12, %rbx
    jb   .Lsvec

.Lssca:                             # scalar tail j = r12 .. n-1
    vmulsd (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc  %rbx
    cmp  %rsi, %rbx
    jb   .Lssca

    # ---- next row -------------------------------------------------------
    lea  (%r8,%rsi,8), %r8          # advance to row i+1 of B
    inc  %r9
    cmp  %rdi, %r9
    jb   .Louter

    pop  %r12
    pop  %rbx
    vzeroupper
    ret
