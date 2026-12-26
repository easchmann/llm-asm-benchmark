/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   D = alpha * A * B * C + beta * D      (all matrices row-major)
 *
 *   phase 1 :  tmp = alpha * (A * B)          (ni x nj)
 *   phase 2 :  D   = tmp * C + beta * D       (ni x nl)
 *
 * SysV ABI: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
 *           r8=tmp, r9=A,  B at 16(%rbp), C at 24(%rbp), D at 32(%rbp).
 */

    .text
    .globl  mm2
    .type   mm2, @function

/* ------------------------------------------------------------------
 * Row kernels.  %ymm2 holds a scalar broadcast into all 4 lanes
 * (the low lane is used by the scalar tail).
 *   LOOP_SET   *pd      = s * *ps        (pd, ps advanced)
 *   LOOP_ADD   *pd      = *pd + s * *ps  (pd, ps advanced)
 *   LOOP_SCALE *pd      = s * *pd        (pd advanced)
 * cnt is destroyed.  AVX 4-wide loop + scalar tail.
 * ------------------------------------------------------------------ */
    .macro  LOOP_SET pd, ps, cnt, tag
.L\tag\()_v:
    cmpq    $4, \cnt
    jb      .L\tag\()_t
    vmovupd (\ps), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (\pd)
    addq    $32, \pd
    addq    $32, \ps
    subq    $4, \cnt
    jmp     .L\tag\()_v
.L\tag\()_t:
    testq   \cnt, \cnt
    jz      .L\tag\()_e
.L\tag\()_x:
    vmovsd  (\ps), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (\pd)
    addq    $8, \pd
    addq    $8, \ps
    decq    \cnt
    jnz     .L\tag\()_x
.L\tag\()_e:
    .endm

    .macro  LOOP_ADD pd, ps, cnt, tag
.L\tag\()_v:
    cmpq    $4, \cnt
    jb      .L\tag\()_t
    vmovupd (\pd), %ymm3
    vmovupd (\ps), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (\pd)
    addq    $32, \pd
    addq    $32, \ps
    subq    $4, \cnt
    jmp     .L\tag\()_v
.L\tag\()_t:
    testq   \cnt, \cnt
    jz      .L\tag\()_e
.L\tag\()_x:
    vmovsd  (\pd), %xmm3
    vmovsd  (\ps), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (\pd)
    addq    $8, \pd
    addq    $8, \ps
    decq    \cnt
    jnz     .L\tag\()_x
.L\tag\()_e:
    .endm

    .macro  LOOP_SCALE pd, cnt, tag
.L\tag\()_v:
    cmpq    $4, \cnt
    jb      .L\tag\()_t
    vmovupd (\pd), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (\pd)
    addq    $32, \pd
    subq    $4, \cnt
    jmp     .L\tag\()_v
.L\tag\()_t:
    testq   \cnt, \cnt
    jz      .L\tag\()_e
.L\tag\()_x:
    vmovsd  (\pd), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (\pd)
    addq    $8, \pd
    decq    \cnt
    jnz     .L\tag\()_x
.L\tag\()_e:
    .endm

/* ------------------------------------------------------------------ */

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    /* save the arguments */
    vmovsd  %xmm0, -72(%rbp)        /* alpha   */
    vmovsd  %xmm1, -80(%rbp)        /* beta    */

    movq    %rdi, %r12              /* ni      */
    movq    %rsi, %r13              /* nj      */
    movq    %rdx, %r14              /* nk      */
    movq    %rcx, %r15              /* nl      */
    movq    %r8,  %rbx              /* tmp     (base) */

    movq    16(%rbp), %rax          /* B */
    movq    %rax, -48(%rbp)
    movq    24(%rbp), %rax          /* C */
    movq    %rax, -56(%rbp)
    movq    32(%rbp), %rax          /* D */
    movq    %rax, -64(%rbp)

    movq    %r13, %r11
    shlq    $3, %r11                /* r11 = 8*nj  (row stride of B/tmp) */

    /* ==============================================================
     * phase 1 :  tmp = alpha * (A * B)
     *
     * for i
     *   tmp[i][j] = A[i][0]*B[0][j]
     *   tmp[i][j] += A[i][k]*B[k][j]   (k = 1..nk-1)
     *   tmp[i][j] *= alpha
     *
     * r8  = &tmp[i][0]        r9  = &A[i][k]  (walks ever forward)
     * rcx = &B[k][0]          rax = k counter (remaining)
     * ============================================================== */
    testq   %r12, %r12
    jle     .Lphase2

    movq    %rbx, %r8               /* tmp row pointer */
    movq    %r12, %rsi              /* i counter */
.Li1:
    /* k = 0 : tmp = A[i][0] * B[0] */
    vbroadcastsd (%r9), %ymm2       /* ymm2 = A[i][0]      */
    movq    %r8,  %rdi              /* dest  = &tmp[i][0]  */
    movq    -48(%rbp), %rcx         /* src   = &B[0][0]    */
    movq    %r13, %rdx              /* count = nj          */
    LOOP_SET  %rdi, %rcx, %rdx, p1init

    addq    $8, %r9                 /* -> A[i][1] */
    movq    %r14, %rax
    decq    %rax                    /* nk-1 further rows of B */
    jz      .Lscale1
.Lk1:
    vbroadcastsd (%r9), %ymm2       /* ymm2 = A[i][k] */
    movq    %r8,  %rdi
    movq    %r13, %rdx
    LOOP_ADD  %rdi, %rcx, %rdx, p1acc  /* rcx ends on B row k+1 */
    addq    $8, %r9                 /* -> A[i][k+1] */
    decq    %rax
    jnz     .Lk1

.Lscale1:
    vbroadcastsd -72(%rbp), %ymm2   /* ymm2 = alpha */
    movq    %r8,  %rdi
    movq    %r13, %rdx
    LOOP_SCALE %rdi, %rdx, p1mul

    addq    %r11, %r8               /* -> tmp[i+1][0] */
    decq    %rsi
    jnz     .Li1

    /* ==============================================================
     * phase 2 :  D = tmp * C + beta * D
     *
     * for i
     *   D[i][l] *= beta
     *   for j:  D[i][l] += tmp[i][j] * C[j][l]
     *
     * r8  = &tmp[i][j]   r9 = &D[i][0]   rcx = &C[j][0]
     * r10 = 8*nl (row stride of C/D)
     * ============================================================== */
.Lphase2:
    testq   %r12, %r12
    jle     .Ldone

    movq    %r15, %r10
    shlq    $3, %r10                /* r10 = 8*nl */
    movq    %rbx, %r8               /* tmp pointer */
    movq    -64(%rbp), %r9          /* D pointer   */
    movq    %r12, %rsi              /* i counter   */
.Li2:
    /* D[i][*] *= beta */
    vbroadcastsd -80(%rbp), %ymm2   /* ymm2 = beta */
    movq    %r9,  %rdi
    movq    %r15, %rdx
    LOOP_SCALE %rdi, %rdx, p2scale

    /* D[i][*] += tmp[i][j] * C[j][*] */
    movq    -56(%rbp), %rcx         /* C walking pointer (row j) */
    movq    %r13, %rax              /* j counter */
.Lj2:
    vbroadcastsd (%r8), %ymm2       /* ymm2 = tmp[i][j] */
    movq    %r9,  %rdi
    movq    %r15, %rdx
    LOOP_ADD  %rdi, %rcx, %rdx, p2acc  /* rcx ends on C row j+1 */
    addq    $8, %r8                 /* -> tmp[i][j+1] */
    decq    %rax
    jnz     .Lj2

    addq    %r10, %r9               /* -> D[i+1][0] */
    decq    %rsi
    jnz     .Li2

.Ldone:
    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
