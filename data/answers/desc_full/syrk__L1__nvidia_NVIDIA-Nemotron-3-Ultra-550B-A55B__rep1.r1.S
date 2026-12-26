/*
 * syrk: Symmetric rank-k update (lower triangle)
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Computes C := beta*C + alpha*A*A^T, updating only the lower triangle of C (j <= i).
 * Matrices are stored in row-major order.
 */
.text
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to working registers
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* m */
    movq    %rdx, %r14          /* C */
    movq    %rcx, %r15          /* A */
    vmovapd %xmm0, %xmm4        /* alpha */
    vmovapd %xmm1, %xmm5        /* beta */

    /* Precompute increments: m*8 and n*8 */
    movq    %r13, %r8
    shlq    $3, %r8             /* r8 = m * 8 */
    movq    %r12, %r9
    shlq    $3, %r9             /* r9 = n * 8 */

    /* Initialize outer loop (i) */
    xorq    %rbx, %rbx          /* i = 0 */
    movq    %r15, %rsi          /* base_A_i = A */
    movq    %r14, %rcx          /* base_C_i = C */

.loop_i:
    cmpq    %r12, %rbx
    jge     .end_i

    /* Initialize inner loop (j) */
    xorq    %rbp, %rbp          /* j = 0 */
    movq    %r15, %rdi          /* base_A_j = A */

.loop_j:
    cmpq    %rbx, %rbp
    jg      .end_j

    /* Compute dot product of row i (rsi) and row j (rdi) */
    vxorpd  %ymm6, %ymm6, %ymm6 /* accumulator = 0 */
    xorq    %rax, %rax          /* k = 0 */

    /* Vector loop limit: largest multiple of 4 <= m */
    movq    %r13, %r10
    andq    $-4, %r10           /* r10 = m & ~3 */

.loop_k_vec:
    cmpq    %r10, %rax
    jge     .end_k_vec

    vmovupd (%rsi,%rax,8), %ymm0    /* load 4 elements from row i */
    vmovupd (%rdi,%rax,8), %ymm1    /* load 4 elements from row j */
    vmulpd  %ymm1, %ymm0, %ymm0     /* multiply */
    vaddpd  %ymm0, %ymm6, %ymm6     /* accumulate */
    addq    $4, %rax
    jmp     .loop_k_vec

.end_k_vec:
    /* Horizontal sum of ymm6 (4 doubles) to xmm6 low 64 bits */
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6     /* now xmm6[63:0] holds the sum */

    /* Scalar remainder loop */
    movq    %r10, %rax
.loop_k_scalar:
    cmpq    %r13, %rax
    jge     .end_k_scalar

    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  (%rdi,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %rax
    jmp     .loop_k_scalar

.end_k_scalar:
    /* Multiply dot product by alpha */
    vmulsd  %xmm4, %xmm6, %xmm6

    /* Load C[i][j], multiply by beta, add, store */
    vmovsd  (%rcx,%rbp,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rbp,8)

    /* Next j */
    incq    %rbp
    addq    %r8, %rdi             /* base_A_j += m*8 */
    jmp     .loop_j

.end_j:
    /* Next i */
    incq    %rbx
    addq    %r8, %rsi             /* base_A_i += m*8 */
    addq    %r9, %rcx             /* base_C_i += n*8 */
    jmp     .loop_i

.end_i:
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
