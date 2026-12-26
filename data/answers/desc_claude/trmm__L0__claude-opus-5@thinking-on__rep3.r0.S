/* trmm: B := alpha * (unit lower triangular A)^T-style accumulation
 *
 *   void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   for (i = 0; i < m; i++)
 *     for (j = 0; j < n; j++) {
 *       for (k = i+1; k < m; k++)
 *         B[i*n+j] += A[k*m+i] * B[k*n+j];
 *       B[i*n+j] *= alpha;
 *     }
 *
 * Arguments: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Strategy: rows of B are processed in increasing i (rows k > i are still
 * untouched, as required).  Rows are handled two at a time so that each
 * streamed row k of B is loaded once and used for two update rows, halving
 * the memory traffic.  For a pair (i, i+1):
 *
 *   (A)  Ri  += A[(i+1)*m+i] * Ri1                      (Ri1 still original)
 *   (B)  for k = i+2 .. m-1:
 *            Ri  += A[k*m+i]   * Rk
 *            Ri1 += A[k*m+i+1] * Rk                     (Rk still original)
 *   (C)  Ri *= alpha ;  Ri1 *= alpha
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  trmm
        .type   trmm, @function

/* scale one row (pointer \p, n doubles) by alpha held in ymm15 */
.macro  SCALEROW p
        xorl    %ebx, %ebx
        cmpq    %r14, %rbx
        jae     2f
1:
        vmulpd  (\p,%rbx), %ymm15, %ymm0
        vmovupd %ymm0, (\p,%rbx)
        addq    $32, %rbx
        cmpq    %r14, %rbx
        jb      1b
2:
        cmpq    %r9, %rbx
        jae     4f
3:
        vmulsd  (\p,%rbx), %xmm15, %xmm0
        vmovsd  %xmm0, (\p,%rbx)
        addq    $8, %rbx
        cmpq    %r9, %rbx
        jb      3b
4:
.endm

trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        vbroadcastsd    %xmm0, %ymm15           /* alpha in all lanes      */

        leaq    0(,%rsi,8), %r9                 /* r9  = n*8 (row bytes)   */
        movq    %rsi, %r14
        andq    $-4, %r14
        shlq    $3, %r14                        /* r14 = (n & ~3)*8        */
        movq    %rsi, %r15
        andq    $-8, %r15
        shlq    $3, %r15                        /* r15 = (n & ~7)*8        */

        leaq    0(,%rdi,8), %r12                /* r12 = m*8               */
        movq    %rdi, %rsi                      /* rsi = m                 */
        movq    %rcx, %r10                      /* r10 = &B[i*n], i = 0    */
        leaq    (%rdx,%r12), %rbp               /* rbp = &A[(i+1)*m+i]     */
        leaq    16(%r12,%r12), %rcx             /* rcx = 2*(m+1)*8         */
        xorl    %r8d, %r8d                      /* r8  = i                 */

/* ---------------------------------------------------------------- */
.Lgroup:
        leaq    2(%r8), %rax
        cmpq    %rsi, %rax
        jg      .Lsingle                        /* only row m-1 remains    */

        leaq    (%r10,%r9), %rdi                /* rdi = &B[(i+1)*n]       */

/* ---- step (A): Ri += A[(i+1)*m+i] * Ri1 ------------------------ */
        vbroadcastsd    (%rbp), %ymm14
        xorl    %ebx, %ebx
        cmpq    %r14, %rbx
        jae     .LA_tail
.LA_v4:
        vmovupd (%rdi,%rbx), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vaddpd  (%r10,%rbx), %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rbx)
        addq    $32, %rbx
        cmpq    %r14, %rbx
        jb      .LA_v4
.LA_tail:
        cmpq    %r9, %rbx
        jae     .LA_done
.LA_t1:
        vmovsd  (%rdi,%rbx), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vaddsd  (%r10,%rbx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rbx)
        addq    $8, %rbx
        cmpq    %r9, %rbx
        jb      .LA_t1
.LA_done:

/* ---- step (B): k = i+2 .. m-1 ---------------------------------- */
        movq    %rsi, %r13
        subq    %r8, %r13
        subq    $2, %r13                        /* r13 = m - i - 2         */
        jle     .Lpair_scale

        leaq    (%rbp,%r12), %rax               /* &A[(i+2)*m+i]           */
        leaq    (%rdi,%r9), %r11                /* &B[(i+2)*n]             */

.Lk_loop:
        vbroadcastsd    (%rax), %ymm13          /* A[k*m+i]                */
        vbroadcastsd    8(%rax), %ymm14         /* A[k*m+i+1]              */

        xorl    %ebx, %ebx
        cmpq    %r15, %rbx
        jae     .LB_v4
.LB_v8:
        vmovupd (%r11,%rbx), %ymm0
        vmovupd 32(%r11,%rbx), %ymm3
        vmulpd  %ymm13, %ymm0, %ymm1
        vmulpd  %ymm14, %ymm0, %ymm2
        vmulpd  %ymm13, %ymm3, %ymm4
        vmulpd  %ymm14, %ymm3, %ymm5
        vaddpd  (%r10,%rbx), %ymm1, %ymm1
        vaddpd  (%rdi,%rbx), %ymm2, %ymm2
        vaddpd  32(%r10,%rbx), %ymm4, %ymm4
        vaddpd  32(%rdi,%rbx), %ymm5, %ymm5
        vmovupd %ymm1, (%r10,%rbx)
        vmovupd %ymm2, (%rdi,%rbx)
        vmovupd %ymm4, 32(%r10,%rbx)
        vmovupd %ymm5, 32(%rdi,%rbx)
        addq    $64, %rbx
        cmpq    %r15, %rbx
        jb      .LB_v8
.LB_v4:
        cmpq    %r14, %rbx
        jae     .LB_tail
.LB_v4l:
        vmovupd (%r11,%rbx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm1
        vmulpd  %ymm14, %ymm0, %ymm2
        vaddpd  (%r10,%rbx), %ymm1, %ymm1
        vaddpd  (%rdi,%rbx), %ymm2, %ymm2
        vmovupd %ymm1, (%r10,%rbx)
        vmovupd %ymm2, (%rdi,%rbx)
        addq    $32, %rbx
        cmpq    %r14, %rbx
        jb      .LB_v4l
.LB_tail:
        cmpq    %r9, %rbx
        jae     .LB_done
.LB_t1:
        vmovsd  (%r11,%rbx), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm1
        vmulsd  %xmm14, %xmm0, %xmm2
        vaddsd  (%r10,%rbx), %xmm1, %xmm1
        vaddsd  (%rdi,%rbx), %xmm2, %xmm2
        vmovsd  %xmm1, (%r10,%rbx)
        vmovsd  %xmm2, (%rdi,%rbx)
        addq    $8, %rbx
        cmpq    %r9, %rbx
        jb      .LB_t1
.LB_done:
        addq    %r12, %rax                      /* A row  += m*8           */
        addq    %r9, %r11                       /* B row  += n*8           */
        decq    %r13
        jnz     .Lk_loop

/* ---- step (C): scale both rows by alpha ------------------------ */
.Lpair_scale:
        SCALEROW %r10
        SCALEROW %rdi

        leaq    (%rdi,%r9), %r10                /* next Ri = row i+2       */
        addq    %rcx, %rbp                      /* A += 2*(m+1)*8          */
        addq    $2, %r8
        cmpq    %rsi, %r8
        jl      .Lgroup
        jmp     .Ldone

/* ---- leftover last row (i = m-1): just scale ------------------- */
.Lsingle:
        SCALEROW %r10

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section        .note.GNU-stack,"",@progbits
