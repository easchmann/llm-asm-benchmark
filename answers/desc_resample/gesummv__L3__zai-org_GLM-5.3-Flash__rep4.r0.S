/* gesummv: y = alpha * (A @ x) + beta * (B @ x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 args: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
 *                      tmp=rcx, x=r8, y=r9
 *
 * Strategy: for each row i, compute dot(row_i(A), x) and dot(row_i(B), x)
 * with AVX (4 doubles per vector iteration, scalar remainder), reduce,
 * scale by alpha/beta and store into y[i].  tmp is not needed.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %rcx              /* rcx = row counter (n) */
    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = 8*n : row stride in bytes */
    movq    %r8, %rdi               /* rdi = base pointer of x (saved) */
    /* rsi = A, rdx = B : advanced one row per iteration */
    /* r8  = running pointer into x, reset each row from rdi */
    /* r9  = running pointer into y */

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     /* accA (ymm2, lane0 also scalar acc) */
    vxorpd  %ymm3, %ymm3, %ymm3     /* accB (ymm3, lane0 also scalar acc) */
    leaq    (%rsi,%r10), %r11       /* r11 = end of current A row */

    /* ---- vector main loop: 4 doubles at a time ---- */
.Lvec_loop:
    movq    %r11, %rax
    subq    %rsi, %rax
    cmpq    $32, %rax
    jb      .Lrem_loop

    vmovupd (%rsi), %ymm4           /* A row block */
    vmovupd (%rdx), %ymm5           /* B row block */
    vmovupd (%r8),  %ymm6           /* x block */

    vmulpd  %ymm4, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2     /* accA += A*x */
    vmulpd  %ymm5, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3     /* accB += B*x */

    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r8
    jmp     .Lvec_loop

    /* ---- scalar remainder: 0..3 doubles ---- */
.Lrem_loop:
    movq    %r11, %rax
    subq    %rsi, %rax
    shrq    $3, %rax
    jz      .Lhsum
.Lrem_body:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmovsd  (%r8),  %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm2, %xmm2     /* accumulate into lane 0 */
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jnz     .Lrem_body

    /* ---- horizontal reduction and final store ---- */
.Lhsum:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     /* lanes: [s0+s2, s1+s3] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* lane0 *= alpha */
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     /* lane0 *= beta */
    vaddsd  %xmm3, %xmm2, %xmm2     /* lane0 = alpha*dotA + beta*dotB */
    vmovsd  %xmm2, (%r9)

    addq    $8, %r9                 /* next y element */
    movq    %rdi, %r8               /* reset x pointer for next row */
    decq    %rcx
    jnz     .Lrow_loop
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
