/* mm2.S - GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes (row-major):
 *   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]         ((ni x nk)·(nk x nj))
 *   D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k]*C[k][j]   ((ni x nj)·(nj x nl))
 *
 * Register/argument mapping (System V):
 *   ni=rdi  nj=rsi  nk=rdx  nl=rcx  alpha=xmm0  beta=xmm1
 *   tmp=r8  A=r9   B=[stack]  C=[stack+8]  D=[stack+16]
 */

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    /* ---- stack frame: 9 qword locals; keeps %rsp 16-byte aligned ---- */
    subq    $72, %rsp

    movq    %rdi, (%rsp)            /* ni */
    movq    %rsi, 8(%rsp)           /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r9, 32(%rsp)           /* A  */
    movq    %r8, 40(%rsp)           /* tmp */
    movq    80(%rsp), %rax          /* B (first stack argument) */
    movq    %rax, 48(%rsp)
    movq    88(%rsp), %rax          /* C */
    movq    %rax, 56(%rsp)
    movq    96(%rsp), %rax          /* D */
    movq    %rax, 64(%rsp)

    vbroadcastsd %xmm0, %ymm13       /* alpha broadcast */
    vbroadcastsd %xmm1, %ymm12       /* beta broadcast */

    /* ================ phase 1: tmp = alpha * (A * B) ================ */
    xorq    %r11, %r11               /* i = 0 */
.Li1:
    cmpq    (%rsp), %r11             /* i < ni ? */
    jge     .Lp1done

    /* r10 = Arow = A + i*nk */
    movq    %r11, %rax
    imulq   16(%rsp), %rax
    addq    32(%rsp), %rax
    movq    %rax, %r10
    /* r9 = Trow = tmp + i*nj */
    movq    %r11, %rax
    imulq   8(%rsp), %rax
    addq    40(%rsp), %rax
    movq    %rax, %r9

    /* zero Trow[0..nj) */
    vxorpd  %xmm3, %xmm3, %xmm3
    movq    %r9, %rcx
    movq    8(%rsp), %r8             /* nj */
    movq    %r8, %rax
    shrq    $2, %rax
.Lzvec:
    testq   %rax, %rax
    jz      .Lztail
    vmovupd %ymm3, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lzvec
.Lztail:
    andq    $3, %r8
    jz      .Lzend
.Lzloop:
    movsd   %xmm3, (%rcx)
    addq    $8, %rcx
    decq    %r8
    jnz     .Lzloop
.Lzend:

    /* Trow += A[i][k] * Brow, over k */
    xorq    %rsi, %rsi               /* k = 0 */
.Lk1:
    cmpq    16(%rsp), %rsi           /* k < nk ? */
    jge     .Lk1done

    vbroadcastsd (%r10,%rsi,8), %ymm1 /* ymm1 = A[i][k] in all lanes */

    /* rdx = Brow = B + k*nj */
    movq    %rsi, %rdx
    imulq   8(%rsp), %rdx
    addq    48(%rsp), %rdx

    movq    %r9, %rcx                /* dst = Trow */
    movq    8(%rsp), %rdi            /* nj */
    movq    %rdi, %rax
    shrq    $2, %rax
.Lv1:
    testq   %rax, %rax
    jz      .Lv1tail
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $32, %rcx
    addq    $32, %rdx
    decq    %rax
    jnz     .Lv1
.Lv1tail:
    movq    %rdi, %rax
    andq    $3, %rax
    jz      .Lv1end
    movsd   (%r10,%rsi,8), %xmm2     /* scalar a = A[i][k] */
.Lv1loop:
    movsd   (%rdx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rax
    jnz     .Lv1loop
.Lv1end:
    incq    %rsi
    jmp     .Lk1
.Lk1done:

    /* Trow *= alpha */
    movq    %r9, %rcx
    movq    8(%rsp), %rdi            /* nj */
    movq    %rdi, %rax
    shrq    $2, %rax
.Lsvec:
    testq   %rax, %rax
    jz      .Lstail
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm13, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lsvec
.Lstail:
    movq    %rdi, %rax
    andq    $3, %rax
    jz      .Lsend
.Lsloop:
    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lsloop
.Lsend:

    incq    %r11
    jmp     .Li1
.Lp1done:

    /* ============ phase 2: D = beta*D + tmp * C ============ */
    xorq    %r11, %r11               /* i = 0 */
.Li2:
    cmpq    (%rsp), %r11             /* i < ni ? */
    jge     .Ldone

    /* r9 = Trow = tmp + i*nj */
    movq    %r11, %rax
    imulq   8(%rsp), %rax
    addq    40(%rsp), %rax
    movq    %rax, %r9
    /* r10 = Drow = D + i*nl */
    movq    %r11, %rax
    imulq   24(%rsp), %rax
    addq    64(%rsp), %rax
    movq    %rax, %r10

    /* Drow *= beta */
    movq    %r10, %rcx
    movq    24(%rsp), %rdi           /* nl */
    movq    %rdi, %rax
    shrq    $2, %rax
.Lbvec:
    testq   %rax, %rax
    jz      .Lbtail
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm12, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lbvec
.Lbtail:
    movq    %rdi, %rax
    andq    $3, %rax
    jz      .Lbend
.Lbloop:
    movsd   (%rcx), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lbloop
.Lbend:

    /* Drow += Trow[k] * Crow, over k (k < nj) */
    xorq    %rsi, %rsi               /* k = 0 */
.Lk2:
    cmpq    8(%rsp), %rsi            /* k < nj ? */
    jge     .Lk2done

    movsd   (%r9,%rsi,8), %xmm6      /* t = tmp[i][k] */
    vbroadcastsd %xmm6, %ymm0

    /* rdx = Crow = C + k*nl */
    movq    %rsi, %rdx
    imulq   24(%rsp), %rdx
    addq    56(%rsp), %rdx

    movq    %r10, %rcx               /* dst = Drow */
    movq    24(%rsp), %rdi           /* nl */
    movq    %rdi, %rax
    shrq    $2, %rax
.Lcvec:
    testq   %rax, %rax
    jz      .Lctail
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq    $32, %rcx
    addq    $32, %rdx
    decq    %rax
    jnz     .Lcvec
.Lctail:
    movq    %rdi, %rax
    andq    $3, %rax
    jz      .Lcend
.Lcloop:
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2             /* xmm0 low lane == t */
    movsd   (%rcx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rcx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rax
    jnz     .Lcloop
.Lcend:
    incq    %rsi
    jmp     .Lk2
.Lk2done:

    incq    %r11
    jmp     .Li2

.Ldone:
    vzeroupper
    addq    $72, %rsp
    ret

    .size   mm2, .-mm2
