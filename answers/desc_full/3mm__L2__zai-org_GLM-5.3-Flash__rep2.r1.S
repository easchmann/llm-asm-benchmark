/* mm3.S — G = (A B)(C D)  via scratch E = A*B, F = C*D
 * GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 (no AVX-512).
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *       stack: 8(rsp)=A 16=B 24=F 32=C 40=D 48=G   (at entry)
 *
 * Strategy:
 *   Phase 1: E[i][j] = sum_k A[i][k] * B[k][j]     (ni x nj)
 *   Phase 2: F[j][l] = sum_m C[j][m] * D[m][l]     (nj x nl)
 *   Phase 3: G[i][l] = sum_j E[i][j] * F[j][l]     (ni x nl)
 * All three have the same shape:
 *   dst_row(i) = 0; then for each k: dst_row(i) += sA[i][k] * sB_row(k)
 * so a single macro (expanded 3 times) implements them. In every phase the
 * row stride of sB equals the destination row length (dcols), and the rows
 * of sA and dst are contiguous, which the macro exploits.
 *
 * NOTE: all size registers passed to the macro are 64-bit registers
 * (rbx, rbp, r13, r14, r15) so every movq is a legal 64-bit move.
 */

    .text
    .globl mm3
    .p2align 4
    .type mm3, @function

/* MM rows, dcols, kcount, dstbase, sAbase, sBbase
 * Uses/clobbers: rax rcx rdx rsi rdi r8 r9 r10 r11 r12, xmm0-2/ymm0-2.
 * Reads (not clobbered): rows, dcols, kcount registers (64-bit).
 * Requires / provides:
 *   rdx = dcols*8 (dst row stride in bytes)
 *   r12 = dcols*8 (sB row stride in bytes)
 *   rsi walks through sA continuously (rows contiguous, row length = kcount)
 *   rdi walks through dst rows by dcols*8 per outer iteration
 */
.macro MM rows, dcols, kcount, dstbase, sAbase, sBbase
    movq    \dcols, %rdx
    shlq    $3, %rdx
    movq    %rdx, %r12                  /* sB row stride (bytes) = dcols*8 */
    movq    \rows, %rax
    movq    \dstbase, %rdi
    movq    \sAbase, %rsi
.Lrow\@:
    /* ---- zero dst row (dcols doubles at %rdi) ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    \dcols, %r8
    movq    %rdi, %r9
    cmpq    $4, %r8
    jl      .Lzt\@
.Lzv\@:
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %r8
    cmpq    $4, %r8
    jge     .Lzv\@
.Lzt\@:
    testq   %r8, %r8
    jz      .Lks\@
.Lzs\@:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .Lzs\@
.Lks\@:
    movq    \kcount, %rcx
    movq    \sBbase, %r10
.Lk\@:
    vbroadcastsd (%rsi), %ymm1         /* a = sA[i][k] broadcast */
    movq    %r10, %r9                  /* sB row k */
    movq    %rdi, %r11                 /* dst row i */
    movq    \dcols, %r8
    cmpq    $4, %r8
    jl      .Lm2\@
.Lm4\@:
    vmulpd  (%r9), %ymm1, %ymm2
    vaddpd  (%r11), %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %r8
    cmpq    $4, %r8
    jge     .Lm4\@
.Lm2\@:
    cmpq    $2, %r8
    jl      .Lm1\@
    vmulpd  (%r9), %xmm1, %xmm2
    vaddpd  (%r11), %xmm2, %xmm2
    vmovupd %xmm2, (%r11)
    addq    $16, %r9
    addq    $16, %r11
    subq    $2, %r8
.Lm1\@:
    testq   %r8, %r8
    jz      .Lnext\@
    vmulsd  (%r9), %xmm1, %xmm2
    vaddsd  (%r11), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
.Lnext\@:
    addq    $8, %rsi                   /* next element of sA row */
    addq    %r12, %r10                 /* next row of sB */
    decq    %rcx
    jnz     .Lk\@
    addq    %rdx, %rdi                 /* next row of dst */
    decq    %rax
    jnz     .Lrow\@
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %rbx                 /* ni */
    movq    %rsi, %rbp                 /* nj */
    movq    %rdx, %r13                 /* nk */
    movq    %rcx, %r14                 /* nl */
    movq    %r8,  %r15                 /* nm */
    movq    %r9,  (%rsp)               /* save E pointer for phase 3 */

    /* Stack argument slots after prologue:
     *   72(%rsp)=A  80(%rsp)=B  88(%rsp)=F  96(%rsp)=C  104(%rsp)=D  112(%rsp)=G
     *   0(%rsp)=E                                              8(%rsp) spare
     */

    /* Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) */
    MM      %rbx, %rbp, %r13, %r9, 72(%rsp), 80(%rsp)

    /* Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) */
    MM      %rbp, %r14, %r15, 88(%rsp), 96(%rsp), 104(%rsp)

    /* Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) */
    MM      %rbx, %r14, %rbp, 112(%rsp), (%rsp), 88(%rsp)

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm3, .-mm3
