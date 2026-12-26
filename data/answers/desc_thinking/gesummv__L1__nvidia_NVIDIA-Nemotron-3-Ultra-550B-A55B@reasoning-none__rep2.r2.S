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
     *   XMM0 = alpha
     *   XMM1 = beta
     *   RCX = A
     *   R8  = B
     *   R9  = tmp
     *   [RSP+8]  = x   (after pushes, 7th arg)
     *   [RSP+16] = y   (after pushes, 8th arg)
     * ---------------------------------------------------------- */

    /* Save callee-saved registers we will clobber */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * After 6 pushes (48 bytes), stack layout (growing down):
     *   0(%rsp)  = saved r15
     *   8(%rsp)  = saved r14
     *  16(%rsp)  = saved r13
     *  24(%rsp)  = saved r12
     *  32(%rsp)  = saved rbp
     *  40(%rsp)  = saved rbx
     *  48(%rsp)  = return address
     *  56(%rsp)  = x   (7th argument)
     *  64(%rsp)  = y   (8th argument)
     * ---------------------------------------------------------- */

    movq    %rdi, %r15        /* r15 = n                     */
    movq    %rcx, %rbx        /* rbx = A                     */
    movq    %r8,  %r12        /* r12 = B                     */
    movq    %r9,  %r13        /* r13 = tmp                   */
    movq    56(%rsp), %r14    /* r14 = x  (7th arg on stack) */
    movq    64(%rsp), %rbp    /* rbp = y  (8th arg on stack) */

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
    leaq    (%rbx,%rax,8), %rsi           /* rsi = A + i*n*8 (bytes) */
    leaq    (%r12,%rax,8), %rdi           /* rdi = B + i*n*8 (bytes) */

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

    /* Horizontal sum of ymm3 -> y_acc (B*x) */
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
    vmovsd  %xmm2, (%r13,%rax,8)          /* tmp[i] */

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
