/* =============================================================================
 * gemver  —  PolyBench-style kernel, x86-64 System V (Linux), GNU as, AT&T.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A,        const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y,  const double *z);
 *
 * A is n x n row-major: A[i][j] = A[i*n + j].  A, x and w are updated in
 * place.  All loop counts are runtime values (n >= 1).
 *
 * Uses VEX-encoded AVX FP instructions only (no AVX-512, no FMA), so the
 * results are bit-exact with the straightforward scalar evaluation of:
 *
 *   for i: for j: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j];
 *   for i: for j: x[i]    = x[i] + (beta*A[j][i])*y[j];
 *   for i:        x[i]    = x[i] + z[i];
 *   for i: for j: w[i]    = w[i] + (alpha*A[i][j])*x[j];
 *
 * Part 2 has its i/j loops interchanged for unit-stride access to A and x;
 * since no arrays overlap, each x[i] still receives its partial sums in
 * ascending-j order and each term is formed as (beta*A)*y, so the floating
 * point results are identical to the original loop order.
 *
 * Args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2;
 *       w = 16(%rbp), x = 24(%rbp), y = 32(%rbp), z = 40(%rbp).
 * ==========================================================================*/

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        .byte   0xf3, 0x0f, 0x1e, 0xfa          /* endbr64 (NOP without CET) */

        push    %rbp                            /* frame pointer for stack args */
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $24, %rsp                       /* keep %rsp 16-byte aligned + scratch */

        mov     16(%rbp), %rbx                  /* rbx = w */
        mov     24(%rbp), %r12                  /* r12 = x */
        mov     32(%rbp), %r13                  /* r13 = y */
        mov     40(%rbp), %r14                  /* r14 = z */

        mov     %rdi, %r11                      /* r11 = n                */
        shl     $3, %rdi                        /* rdi = n*8: row stride  */
        mov     %rsi, %r10                      /* r10 = A                */
        mov     %r11, %r15
        and     $-4, %r15                       /* r15 = n & ~3 (SIMD end) */

        vmovsd  %xmm1, (%rsp)                   /* spill beta  for broadcast */
        vmovsd  %xmm0, 8(%rsp)                  /* spill alpha for broadcast */

/* ---------------------------- part 1 -------------------------------------- */
        mov     %r10, %rsi                      /* rsi = current A row      */
        xor     %eax, %eax                      /* i = 0                    */
.Lrow1:
        vbroadcastsd (%rdx), %ymm14             /* u1[i]                    */
        add     $8, %rdx
        vbroadcastsd (%r8), %ymm15              /* u2[i]                    */
        add     $8, %r8
        xor     %ebp, %ebp                      /* j = 0                    */
        cmp     %r15, %rbp
        jae     .Ltail1
.Lblk1:
        vmovupd (%rcx,%rbp,8), %ymm2            /* v1[j..j+3]               */
        vmulpd  %ymm14, %ymm2, %ymm2            /* u1[i]*v1[j]              */
        vmovupd (%rsi,%rbp,8), %ymm3            /* A[i][j..j+3]             */
        vaddpd  %ymm2, %ymm3, %ymm3             /* A + u1v1                 */
        vmovupd (%r9,%rbp,8), %ymm4             /* v2[j..j+3]               */
        vmulpd  %ymm15, %ymm4, %ymm4            /* u2[i]*v2[j]              */
        vaddpd  %ymm4, %ymm3, %ymm3             /* + u2v2                   */
        vmovupd %ymm3, (%rsi,%rbp,8)
        add     $4, %rbp
        cmp     %r15, %rbp
        jb      .Lblk1
.Ltail1:
        mov     %r15, %rbp                      /* j = n & ~3               */
        cmp     %r11, %rbp
        jae     .Lnext1
.Lelt1:
        vmovsd  (%rcx,%rbp,8), %xmm2            /* v1[j]                    */
        vmulsd  %xmm14, %xmm2, %xmm2            /* u1[i]*v1[j]              */
        vmovsd  (%rsi,%rbp,8), %xmm3            /* A[i][j]                  */
        vaddsd  %xmm2, %xmm3, %xmm3             /* A + u1v1                 */
        vmovsd  (%r9,%rbp,8), %xmm4             /* v2[j]                    */
        vmulsd  %xmm15, %xmm4, %xmm4            /* u2[i]*v2[j]              */
        vaddsd  %xmm4, %xmm3, %xmm3             /* + u2v2                   */
        vmovsd  %xmm3, (%rsi,%rbp,8)
        inc     %rbp
        cmp     %r11, %rbp
        jb      .Lelt1
.Lnext1:
        add     %rdi, %rsi                      /* next A row               */
        inc     %rax
        cmp     %r11, %rax
        jl      .Lrow1

/* ---------------------------- part 2 --------------------------------------
 * x[i] = x[i] + (beta*A[j][i])*y[j], reduced over ascending j.
 * Loops interchanged: unit stride on A row j and on x; per-element order
 * of additions and multiplications is unchanged, so results are identical.
 * rax=j  rsi=A row j  rbp=i  r12=x  r13=y  ymm6=beta^4  ymm7=y[j]^4
 * ------------------------------------------------------------------------- */
        mov     %r10, %rsi                      /* A row of j = 0           */
        vbroadcastsd (%rsp), %ymm6              /* beta                     */
        xor     %eax, %eax                      /* j = 0                    */
.Lrow2:
        vbroadcastsd (%r13,%rax,8), %ymm7       /* y[j]                     */
        xor     %ebp, %ebp                      /* i = 0                    */
        cmp     %r15, %rbp
        jae     .Ltail2
.Lblk2:
        vmovupd (%rsi,%rbp,8), %ymm2            /* A[j][i..i+3]             */
        vmulpd  %ymm6, %ymm2, %ymm2             /* * beta                   */
        vmulpd  %ymm7, %ymm2, %ymm2             /* * y[j]                   */
        vmovupd (%r12,%rbp,8), %ymm3            /* x[i..i+3]                */
        vaddpd  %ymm2, %ymm3, %ymm3             /* x + term                 */
        vmovupd %ymm3, (%r12,%rbp,8)
        add     $4, %rbp
        cmp     %r15, %rbp
        jb      .Lblk2
.Ltail2:
        mov     %r15, %rbp
        cmp     %r11, %rbp
        jae     .Lnext2
.Lelt2:
        vmovsd  (%rsi,%rbp,8), %xmm2            /* A[j][i]                  */
        vmulsd  %xmm1, %xmm2, %xmm2             /* * beta                   */
        vmulsd  %xmm7, %xmm2, %xmm2             /* * y[j]                   */
        vmovsd  (%r12,%rbp,8), %xmm3            /* x[i]                     */
        vaddsd  %xmm2, %xmm3, %xmm3             /* x + term                 */
        vmovsd  %xmm3, (%r12,%rbp,8)
        inc     %rbp
        cmp     %r11, %rbp
        jb      .Lelt2
.Lnext2:
        add     %rdi, %rsi                      /* next A row               */
        inc     %rax
        cmp     %r11, %rax
        jl      .Lrow2

/* ---------------------------- part 3 --------------------------------------
 * x[i] += z[i]     (rax = cursor, r12 = x, r14 = z)
 * ------------------------------------------------------------------------- */
        xor     %eax, %eax
        cmp     %r15, %rax
        jae     .Ltail3
.Lblk3:
        vmovupd (%r12,%rax,8), %ymm2
        vmovupd (%r14,%rax,8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%rax,8)
        add     $4, %rax
        cmp     %r15, %rax
        jb      .Lblk3
.Ltail3:
        mov     %r15, %rax
        cmp     %r11, %rax
        jae     .Ldone3
.Lelt3:
        vmovsd  (%r12,%rax,8), %xmm2
        vaddsd  (%r14,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rax,8)
        inc     %rax
        cmp     %r11, %rax
        jb      .Lelt3
.Ldone3:

/* ---------------------------- part 4 --------------------------------------
 * w[i] = w[i] + (alpha*A[i][j])*x[j], reduced over ascending j.
 * The four lane products of each SIMD pack are folded into the scalar
 * accumulator one lane at a time in ascending order (vpermilpd /
 * vextractf128), so the reduction order matches the scalar loops exactly.
 * rax=i  rsi=A row i  rbp=j  rbx=w  r12=x  xmm5=acc  ymm6=alpha^4
 * ------------------------------------------------------------------------- */
        mov     %r10, %rsi                      /* current A row            */
        vbroadcastsd 8(%rsp), %ymm6             /* alpha                    */
        xor     %eax, %eax                      /* i = 0                    */
.Lrow4:
        vmovsd  (%rbx,%rax,8), %xmm5            /* acc = w[i]               */
        xor     %ebp, %ebp                      /* j = 0                    */
        cmp     %r15, %rbp
        jae     .Ltail4
.Lblk4:
        vmovupd (%rsi,%rbp,8), %ymm2            /* A[i][j..j+3]             */
        vmulpd  %ymm6, %ymm2, %ymm2             /* * alpha                  */
        vmovupd (%r12,%rbp,8), %ymm3            /* x[j..j+3]                */
        vmulpd  %ymm3, %ymm2, %ymm2             /* * x[j]                   */
        vaddsd  %xmm2, %xmm5, %xmm5             /* acc += t_j               */
        vpermilpd $1, %ymm2, %ymm4              /* [t1 t0 t2 t3]            */
        vaddsd  %xmm4, %xmm5, %xmm5             /* acc += t_{j+1}           */
        vextractf128 $1, %ymm2, %xmm4           /* [t2 t3]                  */
        vaddsd  %xmm4, %xmm5, %xmm5             /* acc += t_{j+2}           */
        vpermilpd $1, %xmm4, %xmm4              /* [t3 t2]                  */
        vaddsd  %xmm4, %xmm5, %xmm5             /* acc += t_{j+3}           */
        add     $4, %rbp
        cmp     %r15, %rbp
        jb      .Lblk4
.Ltail4:
        mov     %r15, %rbp
        cmp     %r11, %rbp
        jae     .Lnext4
.Lelt4:
        vmovsd  (%rsi,%rbp,8), %xmm2            /* A[i][j]                  */
        vmulsd  %xmm0, %xmm2, %xmm2             /* * alpha                  */
        vmulsd  (%r12,%rbp,8), %xmm2, %xmm2     /* * x[j]                   */
        vaddsd  %xmm2, %xmm5, %xmm5             /* acc += t_j               */
        inc     %rbp
        cmp     %r11, %rbp
        jb      .Lelt4
.Lnext4:
        vmovsd  %xmm5, (%rbx,%rax,8)            /* w[i] = acc               */
        add     %rdi, %rsi                      /* next A row               */
        inc     %rax
        cmp     %r11, %rax
        jl      .Lrow4

        vzeroupper
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

.Lfunc_end:
        .size   gemver, .Lfunc_end - gemver
