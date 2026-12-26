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

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    /* Save n and m in callee-saved registers */
    movq    %rdi, %r12         /* r12 = n */
    movq    %rsi, %r13         /* r13 = m */

    /* rbx = m & ~3 (number of doubles in vector part) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r14 = i (row index of C/A row i) */
    /* r11 = j (row index, 0..i) */

    xorl    %r14d, %r14d       /* i = 0 */

L_i_loop:
    cmpq    %r12, %r14
    jae     L_done

    /* For row i, compute A[i] row base */
    /* A[i] starts at A + i * m * 8 */
    movq    %r14, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %rcx, %rax         /* rax = A[i] row base */

    /* r10 will point to A[i][k] for the dot product */
    movq    %rax, %r10

    /* r11 = j = 0 */
    xorl    %r11d, %r11d

L_j_loop:
    cmpq    %r14, %r11
    jg      L_next_i

    /* A[j] row base = A + j * m * 8 */
    movq    %r11, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %rcx, %rax         /* rax = A[j] row base */
    movq    %rax, %r8          /* r8 = A[j] row pointer */

    /* r10 points to A[i][0], r8 points to A[j][0] */

    /* Vector part: process 4 doubles at a time for rbx elements */
    vpxor   %ymm2, %ymm2, %ymm2    /* ymm2 = 0 */

    /* If rbx > 0, do vector loop */
    cmpq    $0, %rbx
    je      L_vec_done

    /* r10 = A[i] + 0, r8 = A[j] + 0, end = A[i] + rbx*8 */
    leaq    (%r10, %rbx, 8), %rcx  /* rcx = end pointer for A[i] vector part */
    movq    %r10, %rax              /* rax = current pointer in A[i] */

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
    /* Reduce ymm2 to scalar in xmm3 */
    /* ymm2 = [s0, s1, s2, s3] (256-bit, 4 doubles) */
    /* Sum: s0+s2, s1+s3, then total */

    /* Move low 128 bits of ymm2 to xmm3: [s0, s1] */
    vmovq   %xmm2, %xmm3
    /* Get high 128 bits of ymm2: [s2, s3] */
    vextractf128 $1, %ymm2, %xmm4

    /* xmm3 = [s0, s1], xmm4 = [s2, s3] */
    vaddpd  %xmm4, %xmm3, %xmm3    /* xmm3 = [s0+s2, s1+s3] */

    /* Add the two elements of xmm3 */
    /* Extract high 64 bits from xmm3 into xmm4 */
    vextractf128 $0, %ymm2, %ymm2  /* dummy to keep ymm2 clean, not needed */
    /* Use movhlps to get high 64 bits of xmm3 */
    movhlps %xmm3, %xmm4
    /* Now xmm4 = [s0+s2, s1+s3] but actually movhlps copies high 64 bits to low */
    /* Actually movhlps xmm4, xmm3 takes high 64 bits of xmm3 and puts in xmm4 */
    /* So xmm4 = (s1+s3), we want to add low 64 bits (s0+s2) */
    /* xmm3 low 64 = s0+s2, xmm4 = s1+s3 */
    addsd   %xmm4, %xmm3
    /* xmm3 low = total vector dot product */

    /* Scalar tail: k from rbx to m-1 */
    /* rax points to A[i][rbx], r8 points to A[j][rbx] */
    movq    %rbx, %r15

L_scalar_loop:
    cmpq    %r13, %r15
    jge     L_scalar_done

    movsd   (%rax), %xmm4
    movsd   (%r8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    addq    $8, %rax
    addq    $8, %r8
    incq    %r15
    jmp     L_scalar_loop

L_scalar_done:
    /* xmm3 low = dot product d */

    /* C[i][j] is at C + (i*n + j) * 8 */
    /* i is in r14, j is in r11 */
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    addq    %rdx, %rax             /* rax = &C[i][j] */

    /* C[i][j] = beta * C[i][j] + alpha * d */
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4           /* beta * C[i][j] */
    mulsd   %xmm0, %xmm3           /* alpha * d */
    addsd   %xmm4, %xmm3           /* beta*C + alpha*d */
    movsd   %xmm3, (%rax)

    /* Next j */
    incq    %r11
    jmp     L_j_loop

L_next_i:
    incq    %r14
    jmp     L_i_loop

L_done:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
