.section .text
.globl trmm
.type trmm, @function

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A: m x m unit lower triangular (row-major)
 * B: m x n matrix (row-major), overwritten with alpha * A^T * B
 *
 * Registers (System V AMD64 ABI):
 *   RDI = m
 *   RSI = n
 *   XMM0 = alpha
 *   RDX = A
 *   RCX = B
 *
 * Returns: void
 */
trmm:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to stable registers */
    movq %rdi, %r15       /* m */
    movq %rsi, %r14       /* n */
    movq %rdx, %r13       /* A */
    movq %rcx, %r12       /* B */

    /* Broadcast alpha to YMM15 (4 doubles) */
    vbroadcastsd %xmm0, %ymm15

    /* Loop over rows i of A^T (columns i of A) from 0 to m-1 */
    xorq %rbx, %rbx       /* i = 0 */
.L_loop_i:
    cmpq %r15, %rbx
    jge .L_done_i

    /* Loop over columns j of B from 0 to n-1 */
    xorq %rbp, %rbp       /* j = 0 */
.L_loop_j:
    cmpq %r14, %rbp
    jge .L_done_j

    /* Determine how many k elements (k = i+1 .. m-1) to process */
    movq %r15, %rax
    subq %rbx, %rax
    decq %rax             /* remaining = m - i - 1 */
    jle .L_no_k_loop      /* No k elements if remaining <= 0 */

    /* Initialize accumulator to zero */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Addresses */
    leaq (%r13,%rbx,8), %r8       /* &A[i][0] -> will add (i+1)*m*8 to get A[i+1][i] */
    leaq (%r12,%rbp,8), %r9       /* &B[0][j] */

    /* Start k = i+1 */
    leaq 1(%rbx), %r10            /* k = i+1 */
    imulq %r15, %r10              /* k * m */
    addq %rbx, %r10               /* k * m + i */
    leaq (%r13,%r10,8), %r10      /* &A[k][i] for k=i+1 */
    leaq (%r12,%r10,8), %r11      /* &B[k][j] for k=i+1 (r11 = B + (i+1)*n + j) */
    /* Correct: B[k][j] = B + k*n + j. k = i+1. */
    movq %r14, %rax
    imulq %r10, %rax             /* This is wrong. r10 is address. */

    /* Recompute B[k][j] base correctly */
    movq %rbx, %rax
    incq %rax                     /* k = i+1 */
    imulq %r14, %rax              /* k * n */
    addq %rbp, %rax               /* k * n + j */
    leaq (%r12,%rax,8), %r11      /* &B[k][j] */

    /* Vectorized loop over k (step 4) */
    movq %rax, %r8                /* Save k index */
    subq %rbx, %r8                /* k - i */
    decq %r8                      /* remaining - 1? Actually remaining = m - i - 1. k starts at i+1. */
    /* Number of k iterations = m - i - 1 */
    movq %r15, %r8
    subq %rbx, %r8
    decq %r8                      /* r8 = count */
    shrq $2, %r8                  /* r8 = count / 4 */
    jz .L_scalar_k_loop

.L_vector_k_loop:
    /* Load 4 elements from A column i (rows k, k+1, k+2, k+3) */
    /* A is row-major: A[row][col]. Column i elements are at A[row*m + i] */
    /* Addresses: A + (k)*m + i, A + (k+1)*m + i, ... not contiguous! */
    /* STRIDED ACCESS! Cannot use contiguous vector load. */
    /* Must load scalar or transpose. This is a major issue. */

    /* Since A is column-accessed (A[k][i] for varying k), elements are spaced by m*8 bytes. */
    /* AVX2 gather? No, AVX2 has vgatherdpd but for double it's vgatherqpd (YMM). */
    /* vgatherqpd requires indices. Might be slower than scalar for small m. */
    /* But m is runtime. We must handle general case. */
    /* Scalar loop is safer and simpler for strided access. */

    jmp .L_scalar_k_loop

.L_scalar_k_loop:
    /* Scalar loop over k = i+1 to m-1 */
    movq %rbx, %r8
    incq %r8                      /* k = i+1 */
.L_k_loop:
    cmpq %r15, %r8
    jge .L_end_k_loop

    /* Load A[k][i] */
    movq %r8, %rax
    imulq %r15, %rax              /* k * m */
    addq %rbx, %rax               /* k * m + i */
    movsd (%r13,%rax,8), %xmm1    /* A[k][i] */

    /* Load B[k][j] */
    movq %r8, %rax
    imulq %r14, %rax              /* k * n */
    addq %rbp, %rax               /* k * n + j */
    movsd (%r12,%rax,8), %xmm2    /* B[k][j] */

    /* Multiply and accumulate */
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0    /* Accumulate in xmm0 (low 64 bits) */

    incq %r8
    jmp .L_k_loop

.L_end_k_loop:
    /* Add diagonal contribution: A[i][i] = 1.0, so add B[i][j] */
    movq %rbx, %rax
    imulq %r14, %rax              /* i * n */
    addq %rbp, %rax               /* i * n + j */
    movsd (%r12,%rax,8), %xmm1    /* B[i][j] */
    vaddsd %xmm1, %xmm0, %xmm0

    /* Scale by alpha and store back to B[i][j] */
    vmulsd %xmm15, %xmm0, %xmm0
    movsd %xmm0, (%r12,%rax,8)

    incq %rbp
    jmp .L_loop_j

.L_done_j:
    incq %rbx
    jmp .L_loop_i

.L_done_i:
    /* Restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.L_no_k_loop:
    /* Only diagonal contribution */
    movq %rbx, %rax
    imulq %r14, %rax              /* i * n */
    addq %rbp, %rax               /* i * n + j */
    movsd (%r12,%rax,8), %xmm0    /* B[i][j] */
    vmulsd %xmm15, %xmm0, %xmm0
    movsd %xmm0, (%r12,%rax,8)
    incq %rbp
    jmp .L_loop_j

.size trmm, .-trmm
