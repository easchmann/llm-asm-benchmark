/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * GNU as, AT&T syntax, x86-64 System V.
 *
 * Correction to the plan: under the SysV ABI the integer/pointer args are
 * ni->rdi, nj->rsi, nk->rdx, nl->rcx, tmp->r8, A->r9 and only B, C, D are
 * on the stack ([rsp+8], [rsp+16], [rsp+24] at entry).  alpha/beta are in
 * xmm0/xmm1.
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    /* --- fetch arguments into callee-saved registers (pre-push offsets) --- */
    movq    %rdi, %rbx              /* rbx = ni */
    movq    %rsi, %rbp              /* rbp = nj */
    movq    %r9,  %r12              /* r12 = A  */
    movq    8(%rsp),  %r13          /* r13 = B  */
    movq    16(%rsp), %r14          /* r14 = C  */
    movq    24(%rsp), %r15          /* r15 = D  */
    movq    %r8,  %rdi              /* rdi = tmp base */

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               /* keep stack 16-byte aligned */

    movq    %rdx, (%rsp)            /* [rsp]   = nk (phase-1 k bound)  */
    movq    %rcx, 8(%rsp)           /* [rsp+8] = nl (phase-2 j bound)  */

    /* --- byte strides --- */
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, %r11              /* r11 = sA = 8*nk */
    movq    %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %r9               /* r9  = sB = 8*nj */
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %rsi              /* rsi = sD = 8*nl */

    vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha in all lanes */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta  in all lanes */

    /* r8 = A + ni*sA : one-past-the-end row pointer for phase 1 */
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r12,%rax), %r8

    movq    %r12, %r10              /* r10 = A row pointer  */
    movq    %rdi, %rdx              /* rdx = tmp row pointer */

/* ================= PHASE 1 : tmp = alpha * (A * B) ================= */
.Li1:
    /* --- zero row i of tmp (nj doubles) --- */
    movq    %rbp, %rcx
    shrq    $2, %rcx                /* floor(nj/4) 4-wide blocks */
    jz      .Lz1tail
    vxorps  %xmm3, %xmm3, %xmm3
.Lz1v:
    vmovupd %ymm3, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lz1v
.Lz1tail:
    movq    %rbp, %rcx
    andq    $3, %rcx                /* nj mod 4 scalar tail */
    jz      .Lz1done
    vxorps  %xmm4, %xmm4, %xmm4
.Lz1t:
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lz1t
.Lz1done:
    subq    %r9, %rdx               /* rdx back to tmp row start */

    /* --- k loop: tmp[i][j] += A[i][k] * B[k][j] --- */
    xorl    %eax, %eax              /* k = 0 */
.Lk1:
    vmovsd  (%r10,%rax,8), %xmm2    /* a = A[i][k] */
    vbroadcastsd %xmm2, %ymm2

    movq    %rbp, %rcx
    shrq    $2, %rcx
    jz      .Lk1tail
.Lk1v:
    vmovupd (%r13), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rdx), %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %r13
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lk1v
.Lk1tail:
    movq    %rbp, %rcx
    andq    $3, %rcx
    jz      .Lk1tdone
.Lk1t:
    vmovsd  (%r13), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %r13
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lk1t
.Lk1tdone:
    subq    %r9, %rdx               /* rdx reset (j loops advanced it by sB) */
    incq    %rax
    cmpq    (%rsp), %rax            /* k < nk ? */
    jb      .Lk1

    /* r13 has advanced nk*sB: rewind to B base (rax == nk here) */
    imulq   %r9, %rax
    subq    %rax, %r13

    /* --- scale tmp row by alpha --- */
    movq    %rbp, %rcx
    shrq    $2, %rcx
    jz      .La1tail
.La1v:
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .La1v
.La1tail:
    movq    %rbp, %rcx
    andq    $3, %rcx
    jz      .La1done
.La1t:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .La1t
.La1done:
    /* alpha loops advanced rdx by exactly sB: it now points at row i+1 */
    addq    %r11, %r10              /* next A row */
    cmpq    %r8, %r10
    jb      .Li1

/* ================= PHASE 2 : D = beta*D + tmp * C ================== */
    movq    8(%rsp), %r12           /* r12 = nl (A base no longer needed) */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    addq    %r15, %rax
    movq    %rax, %r8               /* r8 = D + ni*sD : phase-2 end pointer */
    movq    %rdi, %rdx              /* rdx = tmp row pointer (rides per i)  */

.Li2:
    /* --- scale D row by beta (exactly once per incoming row) --- */
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lb2tail
.Lb2v:
    vmovupd (%r15), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r15)
    addq    $32, %r15
    decq    %rcx
    jnz     .Lb2v
.Lb2tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Lb2done
.Lb2t:
    vmovsd  (%r15), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15)
    addq    $8, %r15
    decq    %rcx
    jnz     .Lb2t
.Lb2done:
    subq    %rsi, %r15              /* r15 back to D row start */

    /* --- k loop: D[i][j] += tmp[i][k] * C[k][j] --- */
    xorl    %eax, %eax              /* k = 0 */
.Lk2:
    vmovsd  (%rdx), %xmm2           /* t = tmp[i][k] */
    vbroadcastsd %xmm2, %ymm2
    addq    $8, %rdx

    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lk2tail
.Lk2v:
    vmovupd (%r14), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r15), %ymm3, %ymm3
    vmovupd %ymm3, (%r15)
    addq    $32, %r14
    addq    $32, %r15
    decq    %rcx
    jnz     .Lk2v
.Lk2tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Lk2tdone
.Lk2t:
    vmovsd  (%r14), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r15), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15)
    addq    $8, %r14
    addq    $8, %r15
    decq    %rcx
    jnz     .Lk2t
.Lk2tdone:
    subq    %rsi, %r15              /* r15 back to D row start for next k */
    incq    %rax
    cmpq    %rbp, %rax              /* k < nj ? */
    jb      .Lk2

    /* r14 has advanced nj*sB: rewind to C base (rax == nj here) */
    imulq   %r9, %rax
    subq    %rax, %r14

    addq    %rsi, %r15              /* next D row (rdx already rides to next tmp row) */
    cmpq    %r8, %r15
    jb      .Li2

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm2, .-mm2
