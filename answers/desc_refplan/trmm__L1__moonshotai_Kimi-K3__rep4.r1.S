/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 *
 * Row i of B becomes
 *   alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])
 * Rows are processed in increasing i; row i only reads rows k > i,
 * which have not been overwritten yet, so the update is done in place.
 *
 * Register use:
 *   rbx = column index j (callee-saved)
 *   r12 = n & -4          (callee-saved)
 *   r9  = row index i
 *   r8  = &B[i][0]
 *   r11 = k
 *   r10 = &B[k][0]
 *   rax = &A[k][i]
 *   ymm0 = alpha broadcast to all lanes (xmm0 keeps alpha in low lane)
 *   ymm2 = broadcast of A[k][i], ymm3/ymm4 = temporaries
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm0     /* all lanes of ymm0 = alpha */

    movq    %rsi, %r12
    andq    $-4, %r12             /* r12 = n & -4 : vector part limit */

    xorq    %r9, %r9              /* i = 0 */
    movq    %rcx, %r8             /* r8 = &B[i][0] */

.Lrow:
    /* accumulate B[i][j] += A[k][i] * B[k][j] for k = i+1 .. m-1 */
    lea     1(%r9), %r11          /* k = i + 1 */
    cmpq    %rdi, %r11
    jge     .Lscale               /* no rows below: just scale */
    lea     (%r8,%rsi,8), %r10    /* r10 = &B[k][0] */
    movq    %r11, %rax
    imulq   %rdi, %rax            /* k*m */
    addq    %r9, %rax             /* k*m + i */
    lea     (%rdx,%rax,8), %rax   /* rax = &A[k][i] */

.Lkloop:
    vbroadcastsd (%rax), %ymm2    /* ymm2 = A[k][i] */
    xorq    %rbx, %rbx            /* j = 0 */
.Lkvec:
    cmpq    %r12, %rbx
    jge     .Lktailc
    vmovupd (%r8,%rbx,8), %ymm3   /* B[i][j..j+3] */
    vmovupd (%r10,%rbx,8), %ymm4  /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lkvec
.Lktailc:
    cmpq    %rsi, %rbx
    jge     .Lknext
.Lktail:
    vmovsd  (%r8,%rbx,8), %xmm3   /* B[i][j] */
    vmovsd  (%r10,%rbx,8), %xmm4  /* B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jl      .Lktail
.Lknext:
    addq    $1, %r11              /* k++ */
    lea     (%r10,%rsi,8), %r10   /* next row of B */
    lea     (%rax,%rdi,8), %rax   /* next row of A, same column i */
    cmpq    %rdi, %r11
    jl      .Lkloop

.Lscale:
    /* B[i][j] *= alpha (diagonal of A counts as 1) */
    xorq    %rbx, %rbx
.Lsvec:
    cmpq    %r12, %rbx
    jge     .Lstailc
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lsvec
.Lstailc:
    cmpq    %rsi, %rbx
    jge     .Lnextrow
.Lstail:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jl      .Lstail

.Lnextrow:
    addq    $1, %r9               /* i++ */
    lea     (%r8,%rsi,8), %r8     /* r8 = &B[i+1][0] */
    cmpq    %rdi, %r9
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
