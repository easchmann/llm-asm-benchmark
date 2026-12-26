    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Row i of the result is alpha * (B[i] + sum_{k>i} A[k][i] * B[k]).
# Rows are processed in increasing i; rows k > i are untouched when row i
# is updated, so everything can be done in place.
#
# Register use:
#   rbx      column index j (callee-saved)
#   r12      n & -4, bound of the 4-wide vector part (callee-saved)
#   r9       row index i
#   r8       &B[i][0], advances by 8*n each row
#   r11      k
#   r10      &B[k][0], advances by 8*n each k
#   rax      &A[k][i], advances by 8*m each k
#   ymm0     alpha in all 4 lanes (xmm0 low lane keeps alpha)
#   ymm2     broadcast A[k][i]
#   ymm3/4   temporaries

trmm:
    pushq   %rbx
    pushq   %r12

    # broadcast alpha into all 4 lanes of ymm0
    vunpcklpd   %xmm0, %xmm0, %xmm0         # [alpha, alpha]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0     # [alpha x 4]

    movq    %rsi, %r12
    andq    $-4, %r12                       # r12 = n & -4

    xorl    %r9d, %r9d                      # i = 0
    movq    %rcx, %r8                       # r8 = &B[0][0]

.Liloop:
    leaq    1(%r9), %r11                    # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale                         # no k iterations: only scale

    # rax = &A[i+1][i]
    leaq    1(%r9), %rax
    imulq   %rdi, %rax                      # (i+1)*m
    addq    %r9, %rax                       # (i+1)*m + i
    leaq    (%rdx,%rax,8), %rax
    # r10 = &B[i+1][0]
    leaq    (%r8,%rsi,8), %r10

.Lkloop:
    vbroadcastsd (%rax), %ymm2              # ymm2 = A[k][i] in all lanes
    xorl    %ebx, %ebx                      # j = 0

.Lkvloop:                                   # 4-wide vector part
    cmpq    %r12, %rbx
    jge     .Lktail
    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lkvloop

.Lktail:
    cmpq    %rsi, %rbx
    jge     .Lknext
.Lksloop:                                   # scalar tail (j = r12 .. n-1)
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jl      .Lksloop

.Lknext:
    leaq    (%rax,%rdi,8), %rax             # &A[k][i] += m
    leaq    (%r10,%rsi,8), %r10             # next row of B
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lkloop

.Lscale:                                    # B[i][*] *= alpha
    xorl    %ebx, %ebx
.Lsvloop:
    cmpq    %r12, %rbx
    jge     .Lstail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lsvloop

.Lstail:
    cmpq    %rsi, %rbx
    jge     .Lnexti
.Lssloop:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jl      .Lssloop

.Lnexti:
    leaq    (%r8,%rsi,8), %r8               # next row of B
    addq    $1, %r9
    cmpq    %rdi, %r9
    jl      .Liloop

    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
