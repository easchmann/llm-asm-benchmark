# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# A is m x m unit lower triangular (only A[k][i] with k > i are read).
# B is m x n, updated in place:
#   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# Rows are processed in increasing i; the sum only reads rows k > i,
# which have not been modified yet, so the in-place update is valid.

    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {alpha, alpha, alpha, alpha}

    movq    %rsi, %r12
    andq    $-4, %r12               # r12 = n & -4 (vectorized column count)

    movq    %rcx, %r8               # r8 = &B[0][0], row-i pointer
    xorl    %r9d, %r9d              # r9 = i = 0

.Lrow:
    cmpq    %rdi, %r9               # while (i < m)
    jge     .Ldone

    leaq    1(%r9), %r11            # r11 = k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale                 # no k if i+1 >= m: just scale

    # r10 = &B[k][0] = B + 8*n*k
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r10

    # rax = &A[k][i] = A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

.Lkloop:
    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i] in all four lanes

    xorl    %ebx, %ebx              # j = 0

# vector part: B[i][j..j+3] += A[k][i] * B[k][j..j+3]
.Lkvec:
    cmpq    %r12, %rbx
    jge     .Lkscalar
    vmovupd (%r8,%rbx,8), %ymm3     # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4    # B[k][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lkvec

# scalar tail: B[i][j] += A[k][i] * B[k][j]
.Lkscalar:
    cmpq    %rsi, %rbx
    jge     .Lknext
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    jmp     .Lkscalar

.Lknext:
    addq    $1, %r11                # k++
    leaq    (%r10,%rsi,8), %r10     # B row pointer += n doubles
    leaq    (%rax,%rdi,8), %rax     # A pointer += m doubles (down a row)
    cmpq    %rdi, %r11
    jl      .Lkloop

# scale row i by alpha
.Lscale:
    xorl    %ebx, %ebx              # j = 0

.Lsvec:
    cmpq    %r12, %rbx
    jge     .Lsscalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lsvec

.Lsscalar:
    cmpq    %rsi, %rbx
    jge     .Lrownext
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    jmp     .Lsscalar

.Lrownext:
    addq    $1, %r9                 # i++
    leaq    (%r8,%rsi,8), %r8       # advance B row-i pointer by n doubles
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
