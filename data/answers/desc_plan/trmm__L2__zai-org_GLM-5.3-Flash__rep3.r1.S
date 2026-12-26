# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B, where A is m x m unit lower triangular
# (only strictly-lower entries A(k,i), k > i, are ever read), and B is
# m x n row-major, overwritten in place.
#
# B_new(i, j) = alpha * ( B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j) )
#
# Rows are processed i = m-1 down to 0 so that all rows k > i are final
# before row i is overwritten.  Vectorized across columns j of B
# (contiguous, 4 doubles per ymm), with a scalar/pair tail for n % 4.
#
# Within a column block the k loop resets its pointers each time; the
# k-loop row pointer pk starts at the *same columns* of row i+1 that the
# block is working on (pk = current write pointer + one row stride),
# and the A-column pointer pa starts at &A[i+1][i].
#
# GNU assembler, AT&T syntax, System V ABI, AVX1 only (no FMA3 needed).

    .text
    .globl trmm
trmm:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    # Save arguments
    mov    %rdi, %r12              # r12 = m
    mov    %rsi, %r13              # r13 = n
    mov    %rdx, %r14              # r14 = A
    mov    %rcx, %r15              # r15 = B
    vmovsd %xmm0, (%rsp)           # stash alpha (xmm0/ymm0 get clobbered)
    vbroadcastsd (%rsp), %ymm3     # ymm3 = alpha broadcast (AVX1 m64 form)

    mov    %r12, %rdi
    dec    %rdi                    # i = m-1

.Louter:
    # rbx = B + 8*i*n          (row base of B row i; acts as moving write ptr)
    mov    %rdi, %rax
    imul   %r13, %rax
    lea    (%r15,%rax,8), %rbx

    # r8 = A + 8*((i+1)*m + i) (&A[i+1][i], start value for pa)
    lea    1(%rdi), %rax
    imul   %r12, %rax
    add    %rdi, %rax
    shl    $3, %rax
    lea    (%r14,%rax), %r8

    # vector blocks: j runs over floor(n/4) blocks of 4 columns
    mov    %r13, %r9
    shr    $2, %r9                 # r9 = n / 4
    test   %r9, %r9
    jz     .Ltail

.Lvloop:
    vmovupd (%rbx), %ymm0          # accumulator = B(i, j..j+3)
    mov    %r12, %rcx
    sub    %rdi, %rcx
    dec    %rcx                    # kcount = m - 1 - i
    lea    (%rbx,%r13,8), %rsi     # pk = &B[i+1][j]  (same columns, next row)
    mov    %r8,  %rdx              # pa = &A[i+1][i]
    test   %rcx, %rcx
    jz     .Lkvdone
.Lkloop_v:
    vbroadcastsd (%rdx), %ymm1     # broadcast A(k,i)
    vmovupd (%rsi), %ymm2          # B(k, j..j+3)
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    lea    (%rdx,%r12,8), %rdx     # pa += 8*m
    lea    (%rsi,%r13,8), %rsi     # pk += 8*n
    dec    %rcx
    jnz    .Lkloop_v
.Lkvdone:
    vmulpd %ymm3, %ymm0, %ymm0     # scale by alpha
    vmovupd %ymm0, (%rbx)          # store back into row i
    add    $32, %rbx               # next 4 columns
    dec    %r9
    jnz    .Lvloop

.Ltail:
    mov    %r13, %r10
    and    $3, %r10                # rt = n & 3
    jz     .Lnext

    # two elements at a time where possible
    mov    %r10, %r11
    shr    $1, %r11                # number of pairs
    jz     .Lsingle

.Lpairloop:
    vmovupd (%rbx), %xmm1          # accumulator = B(i, j), B(i, j+1)
    mov    %r12, %rcx
    sub    %rdi, %rcx
    dec    %rcx                    # kcount = m - 1 - i
    lea    (%rbx,%r13,8), %rsi     # pk = &B[i+1][j]
    mov    %r8,  %rdx              # pa = &A[i+1][i]
    test   %rcx, %rcx
    jz     .Lktdone
.Lkloop_t:
    vmovsd (%rdx), %xmm2           # A(k,i)
    vmulsd (%rsi), %xmm2, %xmm2    # * B(k, j)
    vaddsd %xmm2, %xmm1, %xmm1
    lea    (%rdx,%r12,8), %rdx     # pa += 8*m
    lea    (%rsi,%r13,8), %rsi     # pk += 8*n
    dec    %rcx
    jnz    .Lkloop_t
.Lktdone:
    vmulpd %xmm3, %xmm1, %xmm1     # scale both lanes by alpha
    vmovupd %xmm1, (%rbx)
    add    $16, %rbx
    dec    %r11
    jnz    %r11, .Lpairloop

.Lsingle:
    test   $1, %r10
    jz     .Lnext
    vmovsd (%rbx), %xmm1           # accumulator = B(i, n-1)
    mov    %r12, %rcx
    sub    %rdi, %rcx
    dec    %rcx                    # kcount = m - 1 - i
    lea    (%rbx,%r13,8), %rsi     # pk = &B[i+1][n-1]
    mov    %r8,  %rdx              # pa = &A[i+1][i]
    test   %rcx, %rcx
    jz     .Lksdone
.Lkloop_s:
    vmovsd (%rdx), %xmm2           # A(k,i)
    vmulsd (%rsi), %xmm2, %xmm2    # * B(k, n-1)
    vaddsd %xmm2, %xmm1, %xmm1
    lea    (%rdx,%r12,8), %rdx     # pa += 8*m
    lea    (%rsi,%r13,8), %rsi     # pk += 8*n
    dec    %rcx
    jnz    .Lkloop_s
.Lksdone:
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx)
    add    $8, %rbx

.Lnext:
    dec    %rdi                    # i--
    jns    .Louter

    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    vzeroupper
    ret
