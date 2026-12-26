/* syrk: C = alpha * A * A^T + beta * C (lower triangle, row-major)
 * C is n x n, A is n x m. Only lower triangle of C (j <= i) is updated.
 *
 * System V calling convention:
 *   rdi = n, rsi = m, rdx = C, rcx = A
 *   xmm0 = alpha, xmm1 = beta
 */

    .text
    .globl syrk
    .type syrk, @function
    .code32plus

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Save n and m in callee-saved registers */
    movq    %rdi, %r11         /* r11 = n */
    movq    %rsi, %r12         /* r12 = m */

    /* rbx = m & ~3 (number of doubles in vector part) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* rdx = C base, rcx = A base */
    /* r9 = i (row index of C/A row i) */
    /* r10 = j (row index, 0..i) */
    /* r8 = pointer to A[j] current element */
    /* r13 = pointer to A[i] current element */
    /* r14 = k index for scalar tail */

    xorl    %r9d, %r9d         /* i = 0 */

L_i_loop:
    cmpq    %r11, %r9
    jae     L_done

    /* For row i, compute A[i] row base */
    /* A[i] starts at A + i * m * 8 */
    movq    %r9, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %rcx, %rax         /* rax = A[i] row base */

    /* r13 will point to A[i][k] for the dot product */
    movq    %rax, %r13

    /* r10 = j = 0 */
    xorl    %r10d, %r10d

L_j_loop:
    cmpq    %r9, %r10
    jg      L_next_i

    /* A[j] row base = A + j * m * 8 */
    movq    %r10, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %rcx, %rax         /* rax = A[j] row base */
    movq    %rax, %r8          /* r8 = A[j] row pointer */

    /* r13 points to A[i][0], r8 points to A[j][0] */

    /* Vector part: process 4 doubles at a time for rbx elements */
    vpxor   %ymm2, %ymm2, %ymm2    /* ymm2 = 0 */

    /* If rbx > 0, do vector loop */
    cmpq    $0, %rbx
    je      L_vec_done

    /* r13 = A[i] + 0, r8 = A[j] + 0, end = A[i] + rbx*8 */
    movq    %r13, %rax
    leaq    (%r13, %rbx, 8), %rcx  /* rcx = end pointer for A[i] vector part */

L_vec_loop:
    cmpq    %rcx, %rax
    je      L_vec_done

    vmovupd (%rax), %ymm3
    vmovupd (%r8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %r8
    jmp     L_vec_loop

L_vec_done:
    /* rax = A[i] + rbx*8, r8 = A[j] + rbx*8 */
    /* Reduce ymm2 to scalar in xmm2 */
    /* ymm2 = [s0, s1, s2, s3] (256-bit, 4 doubles) */
    /* Sum: s0+s2, s1+s3, then total */

    /* Move ymm2 to xmm2 (low 128 bits: [s0, s1]) */
    vmovdqu %xmm2, %xmm3
    /* Get high 128 bits of ymm2: [s2, s3] */
    vextractf128 %xmm4, %ymm2, 1

    /* xmm3 = [s0, s1], xmm4 = [s2, s3] */
    vaddpd  %xmm4, %xmm3, %xmm3    /* xmm3 = [s0+s2, s1+s3] */

    /* Add the two elements of xmm3 */
    movhlps %xmm3, %xmm4
    addps   %xmm4, %xmm3
    /* xmm3 low = total vector dot product */

    /* Scalar tail: k from rbx to m-1 */
    movq    %rbx, %r14

L_scalar_loop:
    cmpq    %r12, %r14
    jge     L_scalar_done

    movsd   (%rax), %xmm4
    movsd   (%r8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    addq    $8, %rax
    addq    $8, %r8
    incq    %r14
    jmp     L_scalar_loop

L_scalar_done:
    /* xmm3 low = dot product d */

    /* C[i][j] is at C + (i*n + j) * 8 */
    movq    %r9, %rax
    imulq   %r11, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    addq    %rdx, %rax             /* rax = &C[i][j] */

    /* C[i][j] = beta * C[i][j] + alpha * d */
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4           /* beta * C[i][j] */
    mulsd   %xmm0, %xmm3           /* alpha * d */
    addsd   %xmm4, %xmm3           /* beta*C + alpha*d */
    movsd   %xmm3, (%rax)

    /* Next j */
    incq    %r10
    jmp     L_j_loop

L_next_i:
    incq    %r9
    jmp     L_i_loop

L_done:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
    .code64
