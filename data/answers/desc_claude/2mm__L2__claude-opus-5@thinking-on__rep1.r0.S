/* mm2: D = alpha*A*B*C + beta*D   (tmp = alpha*A*B)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
 * r8=tmp r9=A  16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
 */

    .text

/* ---------------------------------------------------------------
 * Inner kernels.  Scalars: ymm0 (row0), ymm8 (row1), ymm14 = beta.
 * Clobber: rax, rcx, ymm1..ymm6.
 * --------------------------------------------------------------- */

/* d[0..len) = s0 * src[0..len) */
.macro MS1 dst, src, len
    xorq    %rax, %rax
    movq    \len, %rcx
    cmpq    $8, %rcx
    jb      2f
1:
    vmulpd  (\src,%rax,8), %ymm0, %ymm1
    vmulpd  32(\src,%rax,8), %ymm0, %ymm2
    vmovupd %ymm1, (\dst,%rax,8)
    vmovupd %ymm2, 32(\dst,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $4, %rcx
    jb      3f
    vmulpd  (\src,%rax,8), %ymm0, %ymm1
    vmovupd %ymm1, (\dst,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
3:
    testq   %rcx, %rcx
    jz      4f
5:
    vmulsd  (\src,%rax,8), %xmm0, %xmm1
    vmovsd  %xmm1, (\dst,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     5b
4:
.endm

/* d1 = s0*src ; d2 = s1*src */
.macro MS2 d1, d2, src, len
    xorq    %rax, %rax
    movq    \len, %rcx
    cmpq    $8, %rcx
    jb      2f
1:
    vmovupd (\src,%rax,8), %ymm1
    vmovupd 32(\src,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm1, %ymm8, %ymm5
    vmulpd  %ymm2, %ymm8, %ymm6
    vmovupd %ymm3, (\d1,%rax,8)
    vmovupd %ymm4, 32(\d1,%rax,8)
    vmovupd %ymm5, (\d2,%rax,8)
    vmovupd %ymm6, 32(\d2,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $4, %rcx
    jb      3f
    vmovupd (\src,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm3
    vmulpd  %ymm1, %ymm8, %ymm5
    vmovupd %ymm3, (\d1,%rax,8)
    vmovupd %ymm5, (\d2,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
3:
    testq   %rcx, %rcx
    jz      4f
5:
    vmovsd  (\src,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm3
    vmulsd  %xmm1, %xmm8, %xmm5
    vmovsd  %xmm3, (\d1,%rax,8)
    vmovsd  %xmm5, (\d2,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     5b
4:
.endm

/* d += s0*src */
.macro AX1 dst, src, len
    xorq    %rax, %rax
    movq    \len, %rcx
    cmpq    $8, %rcx
    jb      2f
1:
    vmulpd  (\src,%rax,8), %ymm0, %ymm1
    vmulpd  32(\src,%rax,8), %ymm0, %ymm2
    vaddpd  (\dst,%rax,8), %ymm1, %ymm1
    vaddpd  32(\dst,%rax,8), %ymm2, %ymm2
    vmovupd %ymm1, (\dst,%rax,8)
    vmovupd %ymm2, 32(\dst,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $4, %rcx
    jb      3f
    vmulpd  (\src,%rax,8), %ymm0, %ymm1
    vaddpd  (\dst,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
3:
    testq   %rcx, %rcx
    jz      4f
5:
    vmulsd  (\src,%rax,8), %xmm0, %xmm1
    vaddsd  (\dst,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     5b
4:
.endm

/* d1 += s0*src ; d2 += s1*src */
.macro AX2 d1, d2, src, len
    xorq    %rax, %rax
    movq    \len, %rcx
    cmpq    $8, %rcx
    jb      2f
1:
    vmovupd (\src,%rax,8), %ymm1
    vmovupd 32(\src,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm1, %ymm8, %ymm5
    vmulpd  %ymm2, %ymm8, %ymm6
    vaddpd  (\d1,%rax,8), %ymm3, %ymm3
    vaddpd  32(\d1,%rax,8), %ymm4, %ymm4
    vaddpd  (\d2,%rax,8), %ymm5, %ymm5
    vaddpd  32(\d2,%rax,8), %ymm6, %ymm6
    vmovupd %ymm3, (\d1,%rax,8)
    vmovupd %ymm4, 32(\d1,%rax,8)
    vmovupd %ymm5, (\d2,%rax,8)
    vmovupd %ymm6, 32(\d2,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $4, %rcx
    jb      3f
    vmovupd (\src,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm3
    vmulpd  %ymm1, %ymm8, %ymm5
    vaddpd  (\d1,%rax,8), %ymm3, %ymm3
    vaddpd  (\d2,%rax,8), %ymm5, %ymm5
    vmovupd %ymm3, (\d1,%rax,8)
    vmovupd %ymm5, (\d2,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
3:
    testq   %rcx, %rcx
    jz      4f
5:
    vmovsd  (\src,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm3
    vmulsd  %xmm1, %xmm8, %xmm5
    vaddsd  (\d1,%rax,8), %xmm3, %xmm3
    vaddsd  (\d2,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm3, (\d1,%rax,8)
    vmovsd  %xmm5, (\d2,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     5b
4:
.endm

/* d = beta*d + s0*src */
.macro SA1 dst, src, len
    xorq    %rax, %rax
    movq    \len, %rcx
    cmpq    $8, %rcx
    jb      2f
1:
    vmulpd  (\src,%rax,8), %ymm0, %ymm1
    vmulpd  32(\src,%rax,8), %ymm0, %ymm2
    vmulpd  (\dst,%rax,8), %ymm14, %ymm3
    vmulpd  32(\dst,%rax,8), %ymm14, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm1, (\dst,%rax,8)
    vmovupd %ymm2, 32(\dst,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $4, %rcx
    jb      3f
    vmulpd  (\src,%rax,8), %ymm0, %ymm1
    vmulpd  (\dst,%rax,8), %ymm14, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
3:
    testq   %rcx, %rcx
    jz      4f
5:
    vmulsd  (\src,%rax,8), %xmm0, %xmm1
    vmulsd  (\dst,%rax,8), %xmm14, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     5b
4:
.endm

/* d1 = beta*d1 + s0*src ; d2 = beta*d2 + s1*src */
.macro SA2 d1, d2, src, len
    xorq    %rax, %rax
    movq    \len, %rcx
    cmpq    $8, %rcx
    jb      2f
1:
    vmovupd (\src,%rax,8), %ymm1
    vmovupd 32(\src,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm1, %ymm8, %ymm5
    vmulpd  %ymm2, %ymm8, %ymm6
    vmulpd  (\d1,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  32(\d1,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  (\d2,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmulpd  32(\d2,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm3, (\d1,%rax,8)
    vmovupd %ymm4, 32(\d1,%rax,8)
    vmovupd %ymm5, (\d2,%rax,8)
    vmovupd %ymm6, 32(\d2,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $4, %rcx
    jb      3f
    vmovupd (\src,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm3
    vmulpd  %ymm1, %ymm8, %ymm5
    vmulpd  (\d1,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  (\d2,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm3, (\d1,%rax,8)
    vmovupd %ymm5, (\d2,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
3:
    testq   %rcx, %rcx
    jz      4f
5:
    vmovsd  (\src,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm3
    vmulsd  %xmm1, %xmm8, %xmm5
    vmulsd  (\d1,%rax,8), %xmm14, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    vmulsd  (\d2,%rax,8), %xmm14, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm3, (\d1,%rax,8)
    vmovsd  %xmm5, (\d2,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     5b
4:
.endm

/* --------------------------------------------------------------- */

    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp

    movq    16(%rbp), %rax          /* B */
    movq    24(%rbp), %r10          /* C */
    movq    32(%rbp), %r11          /* D */

    movq    %rdi, -48(%rbp)         /* ni  */
    movq    %rsi, -56(%rbp)         /* nj  */
    movq    %rdx, -64(%rbp)         /* nk  */
    movq    %rcx, -72(%rbp)         /* nl  */
    movq    %r8,  -80(%rbp)         /* tmp */
    movq    %r9,  -88(%rbp)         /* A   */
    movq    %rax, -96(%rbp)         /* B   */
    movq    %r10, -104(%rbp)        /* C   */
    movq    %r11, -112(%rbp)        /* D   */

    vmovsd  %xmm0, -120(%rbp)       /* alpha */
    vmovsd  %xmm1, -128(%rbp)       /* beta  */
    vbroadcastsd -120(%rbp), %ymm15
    vbroadcastsd -128(%rbp), %ymm14

/* =========== Phase 1:  tmp = alpha * A * B  (ni x nj) =========== */

    movq    %rsi, %r9
    shlq    $3, %r9                 /* nj*8 */
    movq    %rdx, %rdi
    shlq    $3, %rdi                /* nk*8 */
    movq    %rdi, -136(%rbp)        /* keep a copy (unused later) */

    movq    -48(%rbp), %r12         /* i remaining */
    movq    -80(%rbp), %r13         /* tmp row ptr */
    movq    -88(%rbp), %r14         /* A ptr       */
    /* rsi = nj, rdx = nk already */

    cmpq    $2, %r12
    jb      .Lp1_single

    .p2align 4
.Lp1_i2:
    leaq    (%r13,%r9,1), %r11      /* tmp row i+1 */
    movq    -96(%rbp), %r15         /* B row 0     */
    movq    %rdx, %rbx              /* k count     */

    vbroadcastsd (%r14), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vbroadcastsd (%r14,%rdi,1), %ymm8
    vmulpd  %ymm15, %ymm8, %ymm8
    MS2     %r13, %r11, %r15, %rsi
    addq    $8, %r14
    decq    %rbx
    jz      .Lp1_i2_done

    .p2align 4
.Lp1_k2:
    addq    %r9, %r15
    vbroadcastsd (%r14), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vbroadcastsd (%r14,%rdi,1), %ymm8
    vmulpd  %ymm15, %ymm8, %ymm8
    AX2     %r13, %r11, %r15, %rsi
    addq    $8, %r14
    decq    %rbx
    jnz     .Lp1_k2

.Lp1_i2_done:
    addq    %rdi, %r14              /* skip the second A row */
    leaq    (%r13,%r9,2), %r13      /* advance two tmp rows   */
    subq    $2, %r12
    cmpq    $2, %r12
    jae     .Lp1_i2

.Lp1_single:
    testq   %r12, %r12
    jz      .Lp1_done
    movq    -96(%rbp), %r15
    movq    %rdx, %rbx
    vbroadcastsd (%r14), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    MS1     %r13, %r15, %rsi
    addq    $8, %r14
    decq    %rbx
    jz      .Lp1_done

    .p2align 4
.Lp1_k1:
    addq    %r9, %r15
    vbroadcastsd (%r14), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    AX1     %r13, %r15, %rsi
    addq    $8, %r14
    decq    %rbx
    jnz     .Lp1_k1
.Lp1_done:

/* =========== Phase 2:  D = tmp * C + beta * D  (ni x nl) ======== */

    movq    -72(%rbp), %rsi         /* nl */
    movq    -56(%rbp), %rdx         /* nj */
    movq    %rsi, %r9
    shlq    $3, %r9                 /* nl*8 */
    movq    %rdx, %r8
    shlq    $3, %r8                 /* nj*8 */

    movq    -48(%rbp), %r12         /* i remaining */
    movq    -80(%rbp), %r13         /* tmp ptr     */
    movq    -112(%rbp), %r14        /* D row ptr   */

    cmpq    $2, %r12
    jb      .Lp2_single

    .p2align 4
.Lp2_i2:
    leaq    (%r14,%r9,1), %r11      /* D row i+1 */
    movq    -104(%rbp), %r15        /* C row 0   */
    movq    %rdx, %rbx              /* j count   */

    vbroadcastsd (%r13), %ymm0
    vbroadcastsd (%r13,%r8,1), %ymm8
    SA2     %r14, %r11, %r15, %rsi
    addq    $8, %r13
    decq    %rbx
    jz      .Lp2_i2_done

    .p2align 4
.Lp2_j2:
    addq    %r9, %r15
    vbroadcastsd (%r13), %ymm0
    vbroadcastsd (%r13,%r8,1), %ymm8
    AX2     %r14, %r11, %r15, %rsi
    addq    $8, %r13
    decq    %rbx
    jnz     .Lp2_j2

.Lp2_i2_done:
    addq    %r8, %r13               /* skip the second tmp row */
    leaq    (%r14,%r9,2), %r14      /* advance two D rows      */
    subq    $2, %r12
    cmpq    $2, %r12
    jae     .Lp2_i2

.Lp2_single:
    testq   %r12, %r12
    jz      .Lp2_done
    movq    -104(%rbp), %r15
    movq    %rdx, %rbx
    vbroadcastsd (%r13), %ymm0
    SA1     %r14, %r15, %rsi
    addq    $8, %r13
    decq    %rbx
    jz      .Lp2_done

    .p2align 4
.Lp2_j1:
    addq    %r9, %r15
    vbroadcastsd (%r13), %ymm0
    AX1     %r14, %r15, %rsi
    addq    $8, %r13
    decq    %rbx
    jnz     .Lp2_j1
.Lp2_done:

    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
