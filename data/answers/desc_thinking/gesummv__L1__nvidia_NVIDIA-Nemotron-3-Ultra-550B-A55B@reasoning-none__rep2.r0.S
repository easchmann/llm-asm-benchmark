/* gesummv.S
 * x86-64 AVX2 implementation of:
 *   void gesummv(long n, double alpha, double beta,
 *                const double *A, const double *B,
 *                double *tmp, const double *x, double *y)
 *
 * Computes:  tmp = A*x ; y = B*x ; y = alpha*tmp + beta*y
 * A and B are row-major n×n matrices.  tmp, x, y are length-n vectors.
 * n ≥ 1.  No aliasing between arrays.
 */

.text
.align 32
.global gesummv
.type  gesummv,@function

gesummv:
    /* ------------------------------------------------------------
     * Register assignment (System V AMD64 ABI):
     *   RDI = n
     *   RSI = A
     *   RDX = B
     *   RCX = tmp
     *   R8  = x
     *   R9  = y
     *   XMM0 = alpha
     *   XMM1 = beta
     * ---------------------------------------------------------- */

    /* Save callee-saved registers we will clobber */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        /* r15 = n                     */
    movq    %rsi, %rbx        /* rbx = A                     */
    movq    %rdx, %r12        /* r12 = B                     */
    movq    %rcx, %r13        /* r13 = tmp                   */
    movq    %r8,  %r14        /* r14 = x                     */
    movq    %r9,  %rbp        /* rbp = y                     */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0            /* ymm0 = [alpha,alpha,alpha,alpha] */
    vbroadcastsd  %xmm1, %ymm1            /* ymm1 = [beta, beta, beta, beta]  */

    testq   %r15, %r15
    jle     .Ldone                        /* n == 0 (should not happen per spec) */

    /* ------------------------------------------------------------
     * Main loop:  process one row per iteration.
     * ---------------------------------------------------------- */
    xorl    %eax, %eax                    /* row index i = 0 */
.Lrow_loop:
    /* ---- Pointers to current row of A and B ---- */
    movq    %rbx, %rsi                    /* rsi = A + i*n */
    addq    %rax, %rsi
    movq    %r12, %rdi                    /* rdi = B + i*n */
    addq    %rax, %rdi

    /* ---- Compute tmp[i] = dot(A[i,:], x) ---- */
    vxorpd  %ymm2, %ymm2, %ymm2           /* ymm2 = accumulator for A-row (4 lanes) */
    vxorpd  %ymm3, %ymm3, %ymm3           /* ymm3 = accumulator for B-row (4 lanes) */

    xorl    %ecx, %ecx                    /* column index j = 0 */
.Linner_vec:
    cmpq    %r15, %rcx
    jae     .Linner_scalar_tail

    /* Load 4 doubles from A[i][j..j+3] and x[j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm4          /* ymm4 = A[i][j..j+3] */
    vmovupd (%r14,%rcx,8), %ymm5          /* ymm5 = x[j..j+3]    */
    vfmadd231pd %ymm5, %ymm4, %ymm2       /* ymm2 += ymm4 * ymm5 */

    /* Load 4 doubles from B[i][j..j+3] and x[j..j+3] (x already in ymm5) */
    vmovupd (%rdi,%rcx,8), %ymm6          /* ymm6 = B[i][j..j+3] */
    vfmadd231pd %ymm5, %ymm6, %ymm3       /* ymm3 += ymm6 * ymm5 */

    addq    $4, %rcx
    jmp     .Linner_vec

.Linner_scalar_tail:
    /* Horizontal sum of ymm2 -> tmp[i] */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)          /* tmp[i] = sum */

    /* Horizontal sum of ymm3 -> y_tmp (B*x) */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    /* Scalar cleanup for remaining 0-3 columns */
    movq    %rcx, %r8                     /* r8 = j */
.Lscalar_loop:
    cmpq    %r15, %r8
    jae     .Lscalar_done

    vmovsd  (%rsi,%r8,8), %xmm4           /* A[i][j] */
    vmovsd  (%r14,%r8,8), %xmm5           /* x[j]    */
    vfmadd231sd %xmm5, %xmm4, %xmm2       /* tmp_acc += A*x */

    vmovsd  (%rdi,%r8,8), %xmm4           /* B[i][j] */
    vfmadd231sd %xmm5, %xmm4, %xmm3       /* y_acc   += B*x */

    incq    %r8
    jmp     .Lscalar_loop

.Lscalar_done:
    /* Store tmp[i] */
    vmovsd  %xmm2, (%r13,%rax,8)          /* tmp[i] (overwrites with final scalar sum) */

    /* y[i] = alpha*tmp[i] + beta*y[i] */
    vmovsd  (%r13,%rax,8), %xmm2          /* reload tmp[i] */
    vmulsd  %xmm0, %xmm2, %xmm2           /* alpha*tmp[i] */
    vmovsd  (%rbp,%rax,8), %xmm4          /* y[i] (initial) */
    vmulsd  %xmm1, %xmm4, %xmm4           /* beta*y[i] */
    vaddsd  %xmm4, %xmm2, %xmm2           /* alpha*tmp + beta*y */
    vmovsd  %xmm2, (%rbp,%rax,8)          /* y[i] = result */

    /* Next row */
    incq    %rax
    cmpq    %r15, %rax
    jne     .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
