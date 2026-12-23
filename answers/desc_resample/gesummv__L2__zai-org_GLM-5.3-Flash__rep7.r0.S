/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Computes  y = alpha*A*x + beta*Bx
 *
 * Registers (System V AMD64):
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A
 *   rdx  = B
 *   rcx  = tmp
 *   stack arg 1 (8(%rsp))  = x
 *   stack arg 2 (16(%rsp)) = y
 *
 * Per row i: dotA = sum_j A[i][j]*x[j];  dotB = sum_j B[i][j]*x[j];
 *            y[i] = alpha*dotA + beta*dotB.
 * Vector part: AVX, 4 doubles per pass; tail handled scalar.
 */
    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    /* Load stack-passed pointer arguments */
    movq    8(%rsp), %r8            /* r8 = x   */
    movq    16(%rsp), %r9           /* r9 = y   */

    /* Keep alpha/beta in low-churn registers */
    vmovsd  %xmm0, %xmm0, %xmm14    /* xmm14 = alpha */
    vmovsd  %xmm1, %xmm1, %xmm15    /* xmm15 = beta  */

    movq    %rdi, %r10              /* r10 = row counter (n rows)   */
    leaq    -3(%rdi), %r11          /* r11 = vector-loop limit n-3  */

.Lrow_loop:
    /*
     * ---- dotA = A row . x ----
     */
    movq    %rsi, %rcx              /* rcx = current A row          */
    xorl    %eax, %eax              /* j = 0                        */
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator           */
    vxorpd  %xmm3, %xmm3, %xmm3     /* scalar (tail) accumulator    */

    cmpq    %r11, %rax
    jae     .LremA
.LvecA:
    vmovupd (%r8,%rax,8), %ymm1             /* xmm = x[j..j+3]      */
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2     /* A row * x            */
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .LvecA
.LremA:
    cmpq    %rdi, %rax
    jae     .LdoneA
    vmovsd  (%rcx,%rax,8), %xmm2    /* A[i][j]                      */
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    incq    %rax
    jmp     .LremA
.LdoneA:
    /* horizontal reduction of ymm0, plus scalar tail */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[63:0] = dotA            */

    /*
     * ---- dotB = B row . x ----
     */
    movq    %rdx, %rcx              /* rcx = current B row          */
    xorl    %eax, %eax
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm5, %xmm5, %xmm5

    cmpq    %r11, %rax
    jae     .LremB
.LvecB:
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .LvecB
.LremB:
    cmpq    %rdi, %rax
    jae     .LdoneB
    vmovsd  (%rcx,%rax,8), %xmm2    /* B[i][j]                      */
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rax
    jmp     .LremB
.LdoneB:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[63:0] = dotB            */

    /*
     * ---- y[i] = alpha*dotA + beta*dotB ----
     */
    vmulsd  %xmm0, %xmm14, %xmm6    /* alpha*dotA                   */
    vmulsd  %xmm4, %xmm15, %xmm7    /* beta*dotB                    */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r9)

    /* advance row pointers and output pointer */
    addq    $8, %r9
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    decq    %r10
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
