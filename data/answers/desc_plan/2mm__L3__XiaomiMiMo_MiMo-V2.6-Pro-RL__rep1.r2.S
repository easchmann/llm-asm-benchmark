/* ------------------------------------------------------------------
 * mm2 --  D = beta * D + alpha * ((A * B) * C)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Row-major storage: element (i,j) of a matrix with c columns is at
 * index i*c + j.
 *   A   : ni x nk        B   : nk x nj        C : nj x nl
 *   tmp : ni x nj (scratch)                  D : ni x nl (in/out)
 *
 * Stage 1 : tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 * Stage 2 : D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 * AVX / SSE2 only (VEX encoded throughout), no AVX-512, no calls.
 * ------------------------------------------------------------------ */

        .text
        .globl  mm2
        .type   mm2, @function

/* ------------------------------------------------------------------
 * vbc src : broadcast the double held in the xmm register \src into
 *           all four lanes of %ymm6.
 * ------------------------------------------------------------------ */
        .macro  vbc     src
        vmovddup        \src, %xmm6
        vinsertf128     $1, %xmm6, %ymm6, %ymm6
        .endm

/* ------------------------------------------------------------------
 * KAXPY doadd
 *   doadd = 0 : dst[l]  = s * src[l]      (l = 0 .. n-1)
 *   doadd = 1 : dst[l] += s * src[l]
 *
 * in  : %ymm6 = s (all four lanes hold s)
 *       %r8   = src pointer   (advanced by exactly n elements)
 *       %rax  = dst pointer   (advanced by exactly n elements)
 *       %r9   = n >= 1        (destroyed, ends at 0)
 *
 * The 8 / 4 / 2 / 1 element blocks cover every n >= 1 exactly once.
 * Every block advances %r8 and %rax by the number of elements it
 * processed, so the caller can keep walking the source rows with %r8.
 * All accesses are unaligned (vmovupd), no row alignment is assumed.
 * ------------------------------------------------------------------ */
        .macro  KAXPY   doadd
        cmpq    $8, %r9
        jb      .Lk8e\@

.Lk8\@:
        vmovupd         (%r8), %ymm1
        vmulpd          %ymm6, %ymm1, %ymm2
.if \doadd
        vmovupd         (%rax), %ymm0
        vaddpd          %ymm2, %ymm0, %ymm2
.endif
        vmovupd         %ymm2, (%rax)
        vmovupd         32(%r8), %ymm1
        vmulpd          %ymm6, %ymm1, %ymm2
.if \doadd
        vmovupd         32(%rax), %ymm0
        vaddpd          %ymm2, %ymm0, %ymm2
.endif
        vmovupd         %ymm2, 32(%rax)
        addq    $64, %r8
        addq    $64, %rax
        subq    $8, %r9
        cmpq    $8, %r9
        jae     .Lk8\@

.Lk8e\@:
        cmpq    $4, %r9
        jb      .Lk4e\@
        vmovupd         (%r8), %ymm1
        vmulpd          %ymm6, %ymm1, %ymm2
.if \doadd
        vmovupd         (%rax), %ymm0
        vaddpd          %ymm2, %ymm0, %ymm2
.endif
        vmovupd         %ymm2, (%rax)
        addq    $32, %r8
        addq    $32, %rax
        subq    $4, %r9
.Lk4e\@:
        cmpq    $2, %r9
        jb      .Lk2e\@
        vmovupd         (%r8), %xmm1
        vmulpd          %xmm6, %xmm1, %xmm2
.if \doadd
        vmovupd         (%rax), %xmm0
        vaddpd          %xmm2, %xmm0, %xmm2
.endif
        vmovupd         %xmm2, (%rax)
        addq    $16, %r8
        addq    $16, %rax
        subq    $2, %r9
.Lk2e\@:
        cmpq    $1, %r9
        jb      .Lk1e\@
        vmovsd          (%r8), %xmm1
        vmulsd          %xmm6, %xmm1, %xmm2
.if \doadd
        vmovsd          (%rax), %xmm0
        vaddsd          %xmm2, %xmm0, %xmm2
.endif
        vmovsd          %xmm2, (%rax)
        /* the scalar block must advance the pointers as well, so that
           %r8 walks exactly n elements in total */
        addq    $8, %r8
        addq    $8, %rax
.Lk1e\@:
        .endm

/* ------------------------------------------------------------------
 * KSCALE :  dst[l] *= s            (l = 0 .. n-1)
 *
 * in  : %ymm6 = s (all four lanes hold s)
 *       %rax  = dst pointer   (advanced by exactly n elements)
 *       %r9   = n >= 1        (destroyed, ends at 0)
 * ------------------------------------------------------------------ */
        .macro  KSCALE
        cmpq    $8, %r9
        jb      .Ls8e\@
.Ls8\@:
        vmovupd         (%rax), %ymm1
        vmulpd          %ymm6, %ymm1, %ymm2
        vmovupd         %ymm2, (%rax)
        vmovupd         32(%rax), %ymm1
        vmulpd          %ymm6, %ymm1, %ymm2
        vmovupd         %ymm2, 32(%rax)
        addq    $64, %rax
        subq    $8, %r9
        cmpq    $8, %r9
        jae     .Ls8\@
.Ls8e\@:
        cmpq    $4, %r9
        jb      .Ls4e\@
        vmovupd         (%rax), %ymm1
        vmulpd          %ymm6, %ymm1, %ymm2
        vmovupd         %ymm2, (%rax)
        addq    $32, %rax
        subq    $4, %r9
.Ls4e\@:
        cmpq    $2, %r9
        jb      .Ls2e\@
        vmovupd         (%rax), %xmm1
        vmulpd          %xmm6, %xmm1, %xmm2
        vmovupd         %xmm2, (%rax)
        addq    $16, %rax
        subq    $2, %r9
.Ls2e\@:
        cmpq    $1, %r9
        jb      .Ls1e\@
        vmovsd          (%rax), %xmm1
        vmulsd          %xmm6, %xmm1, %xmm2
        vmovsd          %xmm2, (%rax)
        addq    $8, %rax
.Ls1e\@:
        .endm

/* ================================================================== */
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 6 saved registers = 48 bytes: stack args have moved down   */
        movq    %rdi, %r15              /* ni                         */
        movq    %rsi, %r14              /* nj                         */
        movq    %rdx, %r13              /* nk                         */
        movq    %rcx, %r12              /* nl                         */
        movq    %r8,  %rbx              /* tmp                        */
        movq    %r9,  %rdi              /* A (running row pointer)    */
        movq    56(%rsp), %r10          /* B                          */
        movq    64(%rsp), %rbp          /* C                          */
        movq    72(%rsp), %r11          /* D                          */
        vmovapd %xmm0, %xmm14           /* alpha                      */
        vmovapd %xmm1, %xmm15           /* beta                       */

        /* ------------- stage 1 : tmp = alpha * (A*B) -------------- */
        movq    %rbx, %rsi              /* rowT = tmp                 */
        movq    %r15, %rcx              /* i = ni                     */

.Lrow1:
        movq    %r10, %r8               /* rowB = B                   */
        movq    %r13, %rdx              /* k = nk                     */

        /* k = 0 : rowT[j] = A[i][0] * B[0][j]                       */
        vmovsd  (%rdi), %xmm3           /* a = A[i][0]                */
        addq    $8, %rdi
        vbc     %xmm3
        movq    %rsi, %rax
        movq    %r14, %r9
        KAXPY   0
        subq    $1, %rdx

.Lk1:
        testq   %rdx, %rdx
        jz      .Lk1end
        vmovsd  (%rdi), %xmm3           /* a = A[i][k]                */
        addq    $8, %rdi
        vbc     %xmm3
        movq    %rsi, %rax
        movq    %r14, %r9
        KAXPY   1                       /* rowT[j] += a * B[k][j]     */
        subq    $1, %rdx
        jmp     .Lk1

.Lk1end:
        /* rowT[j] *= alpha                                         */
        vbc     %xmm14
        movq    %rsi, %rax
        movq    %r14, %r9
        KSCALE

        leaq    (%rsi,%r14,8), %rsi     /* rowT += nj * 8             */
        subq    $1, %rcx
        jnz     .Lrow1

        /* ------------- stage 2 : D = beta*D + tmp*C -------------- */
        movq    %rbx, %rsi              /* rowT = tmp                 */
        movq    %r11, %rdi              /* rowD = D                   */
        movq    %r15, %rcx              /* i = ni                     */

.Lrow2:
        /* scale the D row by beta in place                          */
        vbc     %xmm15
        movq    %rdi, %rax
        movq    %r12, %r9
        KSCALE

        movq    %rbp, %r8               /* rowC = C                   */
        movq    %r14, %rdx              /* j = nj                     */

.Lj2:
        testq   %rdx, %rdx
        jz      .Lj2end
        vmovsd  (%rsi), %xmm3           /* t = tmp[i][j]              */
        addq    $8, %rsi
        vbc     %xmm3
        movq    %rdi, %rax
        movq    %r12, %r9
        KAXPY   1                       /* rowD[l] += t * C[j][l]     */
        subq    $1, %rdx
        jmp     .Lj2

.Lj2end:
        leaq    (%rdi,%r12,8), %rdi     /* rowD += nl * 8             */
        subq    $1, %rcx
        jnz     .Lrow2

        /* ---------------------------- done ----------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section        .note.GNU-stack,"",@progbits
