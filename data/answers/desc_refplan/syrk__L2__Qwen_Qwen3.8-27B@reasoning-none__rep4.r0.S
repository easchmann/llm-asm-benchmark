/* syrk: C = alpha * A * A^T + beta * C (lower triangle, row-major)
 * n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx
 * AVX2 256-bit for dot product, unaligned loads.
 */

    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx

    /* rbx = m & ~3, number of full 4-wide groups */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* rdx = C (row i pointer), rcx = A row i pointer */
    /* r8 = A row j pointer (starts at A for each i) */
    /* r9 = current row index i */
    /* r10 = j index */
    /* r11 = k index */

    movq    %rdi, %r9          /* r9 = n, loop counter for i (we'll decrement) */
    /* Actually let's use a different scheme: i from 0 to n-1 */
    /* Let me restart the register allocation more carefully. */

    /* i-loop counter: use r9 to hold i, starting at 0 */
    /* n is in rdi originally, save it */
    movq    %rdi, %r11         /* r11 = n */
    movq    %rdx, %rdx         /* rdx = C base */
    movq    %rcx, %r8          /* r8 will be A row j pointer */

    /* i = 0 */
    movq    $0, %r9

L_i_loop:
    cmpq    %r11, %r9
    jae     L_done

    /* rdx points to C[i][0], r8 points to A[i][0] (row i of A) */
    /* For this row i, we need j = 0..i */
    movq    %rcx, %r10         /* r10 = A base, will be row j pointer */

    /* j = 0 */
    movq    $0, %r8

L_j_loop:
    cmpq    %r9, %r8
    jg      L_next_i

    /* Compute dot = sum_k A[i][k] * A[j][k] */
    /* rdx is C[i][0], but we need A[i][k] and A[j][k] */
    /* A[i] is at original rcx + r9 * m * 8, A[j] is at rcx + r8 * m * 8 */
    /* Let me use r10 for A[j] row, and compute A[i] row address */

    /* A[i] row = rcx + r9 * rbx... wait, rbx was m&~3, not m */
    /* I need m in a register. Let me save m. */
    /* Actually, let me reload m from the original stack... no, it's a runtime arg. */
    /* I'll save m in a callee-saved reg. Let me use r12 for m. */

    /* Hmm, I already used r11 for n. Let me use r12 for m. */
    /* But I need to load m somewhere. The original rsi had m. */

    /* Let me redo: save m in r12 at entry. */

    /* I'll restructure. Let me restart the implementation properly. */
    jmp     L_restart

L_done:
    popq    %rbx
    vzeroupper
    ret

L_restart:
    /* This shouldn't be reached in normal flow; it's just a placeholder */
    popq    %rbx
    ret

    .size syrk, .-syrk

/* Let me rewrite the entire function properly */
    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %r12         /* r12 = m */
    movq    %rdi, %r11         /* r11 = n */
    andq    $-4, %r12          /* r12 = m (for stride), but we need m&~3 for vector count */
    /* Let's use rbx = m & ~3 for the number of elements in vector part */
    andq    %rsi, %rbx, $-4    /* rbx = m & ~3 */

    /* rdx = C base, rcx = A base */
    movq    $0, %r9            /* r9 = i */

L_i:
    cmpq    %r11, %r9
    jae     L_end

    /* Row i of A: rcx + r9 * m * 8 */
    /* Row i of C: rdx + r9 * n * 8 */
    /* For j = 0 to i: */
    movq    $0, %r10           /* r10 = j */

L_j:
    cmpq    %r9, %r10
    jg      L_next_i

    /* A[i] row pointer = rcx + r9 * r12 * 8 */
    /* A[j] row pointer = rcx + r10 * r12 * 8 */
    /* Compute A[i] addr */
    leaq    (%rcx, %r9, 8), %rax      /* This is wrong, need * m * 8 */
    /* Actually: A[i][k] is at A + i * m + k, byte offset = (i*m + k) * 8 */
    /* So A[i] row start = rcx + r9 * r12 * 8 */
    movq    %r9, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %rcx, %rax                 /* rax = A[i] row base */

    movq    %r10, %r8
    imulq   %r12, %r8
    shlq    $3, %r8
    addq    %rcx, %r8                  /* r8 = A[j] row base */

    /* Now compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    /* Vector part: k = 0 to rbx-1 in steps of 4 */
    vpxor   %ymm2, %ymm2, %ymm2        /* ymm2 = 0 (accumulator) */

    leaq    (%rax, %rbx, 1), %r13      /* r13 = A[i] + rbx (end of vector part) */
    /* Wait, I need byte offsets. rbx is count, so byte offset = rbx * 8 */
    leaq    (%rax, %rbx, 8), %r13      /* r13 = A[i] + rbx*8 */

    /* Vector loop: 4 doubles per iteration */
    /* rax points to A[i] current, r8 points to A[j] current */
L_vec:
    cmpq    %r13, %rax
    je      L_vec_done

    vmovupd %rax, %ymm3                 /* load 4 doubles from A[i] */
    vmovupd (%r8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %r8
    jmp     L_vec

L_vec_done:
    /* Reduce ymm2: sum 4 lanes */
    /* ymm2 has [s0, s1, s2, s3], each lane is partial sum of 4 products */
    /* Sum lanes: s0+s2, s1+s3, then total */
    movdqa  %ymm2, %xmm3
    psrldq  $32, %xmm3                  /* shift right by 32 bytes -> [0,0,s0,s1] */
    addpd   %xmm3, %xmm2
    /* Now xmm2 has [s0+s2, s1+s3, _, _] */
    movhlps %xmm2, %xmm3               /* xmm3 = [s1+s3, _, _, _] in low */
    addps   %xmm3, %xmm2
    /* xmm2 low = s0+s1+s2+s3 = dot product (vector part) */

    /* Scalar tail: k from rbx to m-1 */
    /* rax currently at A[i] + rbx*8, r8 at A[j] + rbx*8 */
    /* m total elements, rbx done */
    movq    %r12, %r13                  /* r13 = m */
    /* k = rbx */
    movq    %rbx, %r8                   /* wait, r8 was A[j] pointer, reuse r8 for k? No */

    /* Let me use a different register for k */
    /* rax = A[i] + rbx*8 (already correct) */
    /* r8  = A[j] + rbx*8 (already correct) */
    /* Need to iterate rbx to m-1 */
    movq    %rbx, %r14                   /* r14 = k current */

L_scalar:
    cmpq    %r13, %r14
    jge     L_scalar_done

    movsd   (%rax), %xmm3
    movsd   (%r8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    addq    $8, %rax
    addq    $8, %r8
    incq    %r14
    jmp     L_scalar

L_scalar_done:
    /* xmm2 low = dot product */
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    /* C[i][j] is at C + i*n + j, byte offset = (r9 * n + r10) * 8 */
    movq    %r9, %rax
    imulq   %r11, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    addq    %rdx, %rax                   /* rax = &C[i][j] */

    movsd   (%rax), %xmm3
    mulsd   %xmm1, %xmm3                 /* beta * C[i][j] */
    mulsd   %xmm0, %xmm2                 /* alpha * dot */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rax)

    /* Next j */
    incq    %r10
    jmp     L_j

L_next_i:
    incq    %r9
    jmp     L_i

L_end:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
