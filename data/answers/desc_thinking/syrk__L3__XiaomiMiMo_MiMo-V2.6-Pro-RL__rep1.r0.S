/* ------------------------------------------------------------------------
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C : n x n matrix, A : n x m matrix, both row-major (element (i,j) of a
 * matrix with c columns lives at index i*c + j).
 *
 *   for i = 0 .. n-1
 *       for j = 0 .. i
 *           s        = sum_{k=0}^{m-1} A[i][k] * A[j][k]
 *           C[i][j]  = alpha * s + beta * C[i][j]
 *
 * Entries with j > i are never touched (a vmovsd of 8 bytes is issued only
 * for slots of the lower triangle, including the diagonal).
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * The inner product is evaluated with AVX (4 doubles per ymm), in 16-wide
 * blocks using 4 independent accumulators (helps latency hiding), with a
 * scalar loop for the remaining m % 16 elements.
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 * ------------------------------------------------------------------------
 */

        .text
        .globl  syrk
        .type   syrk, @function

        .p2align 4
syrk:
        /* ---- callee saved registers ---------------------------------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- keep the scalars out of the way ------------------------- */
        vmovaps %xmm0, %xmm12                   /* xmm12 = alpha          */
        vmovaps %xmm1, %xmm13                   /* xmm13 = beta           */

        /* ---- setup --------------------------------------------------- */
        movq    %rdx, %r14                      /* r14  = C (base)        */
        movq    %rcx, %r15                      /* r15  = A (base)        */
        movq    %rsi, %r8                       /* r8   = m               */

        leaq    (,%rsi,8), %rsi                 /* rsi  = 8*m  A row stride */
        leaq    (,%rdi,8), %rdx                 /* rdx  = 8*n  C row stride */
        movq    %rdi, %r12                      /* r12  = n (rows left)     */

        movq    %r8, %rbx
        shrq    $4, %rbx                        /* rbx  = m/16  (16-wide blocks) */
        andq    $15, %r8
        movq    %r8, %r13                       /* r13  = m%16  (scalar tail)    */

        movq    %r14, %r9                       /* r9   = &C[i][0]        */
        movq    %r15, %r11                      /* r11  = &A[i][0]        */
        movq    $1, %rbp                        /* rbp  = i+1  (# of j)   */

        testq   %r12, %r12
        jz      .Ldone

        /* ---- i loop : one row of the lower triangle of C ------------- */
        .p2align 4
.Louter:
        movq    %rbp, %rdi                      /* rdi  = j counter       */
        movq    %r9, %r10                       /* r10  = &C[i][j]        */
        movq    %r15, %rcx                      /* rcx  = &A[j][0] (j=0)  */

        /* ---- j loop over 0 .. i ------------------------------------- */
        .p2align 4
.Linner:
        /* ==== dot(i,j) = sum_k A[i][k]*A[j][k]  ->  xmm0 ============ */
        xorl    %eax, %eax                      /* byte offset            */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm5, %ymm5, %ymm5             /* scalar tail accumulator */

        movq    %rbx, %r8                       /* blocks of 16 doubles   */
        testq   %r8, %r8
        jz      .Ltail

        .p2align 4
.Lbody:
        vmovupd    (%r11,%rax), %ymm4
        vmulpd     (%rcx,%rax), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm0, %ymm0

        vmovupd  32(%r11,%rax), %ymm4
        vmulpd   32(%rcx,%rax), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm1, %ymm1

        vmovupd  64(%r11,%rax), %ymm4
        vmulpd   64(%rcx,%rax), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm2, %ymm2

        vmovupd  96(%r11,%rax), %ymm4
        vmulpd   96(%rcx,%rax), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm3, %ymm3

        addq    $128, %rax
        decq    %r8
        jnz     .Lbody

        /* ---- remaining m%16 elements, scalar ----------------------- */
.Ltail:
        movq    %r13, %r8
        testq   %r8, %r8
        jz      .Lreduce
        .p2align 4
.Ltloop:
        vmovsd  (%r11,%rax), %xmm4
        vmulsd  (%rcx,%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $8, %rax
        decq    %r8
        jnz     .Ltloop

        /* ---- horizontal reduction -> xmm0 = sum -------------------- */
.Lreduce:
        vaddpd        %ymm1, %ymm0, %ymm0
        vaddpd        %ymm3, %ymm2, %ymm2
        vaddpd        %ymm2, %ymm0, %ymm0       /* lane-wise totals       */
        vextractf128  $1, %ymm0, %xmm4
        vaddpd        %xmm4, %xmm0, %xmm0       /* 2 partial sums         */
        vunpckhpd     %xmm0, %xmm0, %xmm4
        vaddsd        %xmm4, %xmm0, %xmm0       /* full vector sum        */
        vaddsd        %xmm5, %xmm0, %xmm0       /* + scalar tail sum      */

        /* ==== C[i][j] = alpha * dot + beta * C[i][j] ================ */
        vmulsd  %xmm12, %xmm0, %xmm0            /* alpha * dot            */
        vmulsd  (%r10), %xmm13, %xmm4           /* beta  * C[i][j]        */
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)

        /* ==== next j ================================================= */
        addq    $8, %r10                        /* next column of C[i]    */
        addq    %rsi, %rcx                      /* next row of A          */
        decq    %rdi
        jnz     .Linner

        /* ==== next i ================================================= */
        addq    %rdx, %r9                       /* &C[i+1][0]             */
        addq    %rsi, %r11                      /* &A[i+1][0]             */
        incq    %rbp                            /* j count = (i+2)        */
        decq    %r12
        jnz     .Louter

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
