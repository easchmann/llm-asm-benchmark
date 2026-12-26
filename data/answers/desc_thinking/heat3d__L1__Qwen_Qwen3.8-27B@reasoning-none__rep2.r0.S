/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 System V calling convention:
 *   %rdi = tsteps
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 *
 * Memory layout: A and B are n x n x n arrays, last index fastest.
 * Element (i,j,k) is at offset ((i*n + j)*n + k) * 8 bytes.
 *
 * The function alternates between A and B as source/destination.
 * Step 0: src=A, dst=B
 * Step 1: src=B, dst=A
 * etc.
 */

    .globl heat3d
    .type heat3d, @function

heat3d:
    /*
     * Save callee-saved registers we'll use: rbx, rbp, r12, r13, r14, r15
     * We'll use:
     *   r12 = A pointer
     *   r13 = B pointer
     *   r14 = n
     *   r15 = tsteps (loop counter)
     *   rbx = some loop variable
     *   rbp = some loop variable
     */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12          /* r12 = A */
    movq    %rcx, %r13          /* r13 = B */
    movq    %rsi, %r14          /* r14 = n */
    movq    %rdi, %r15          /* r15 = tsteps */

    /*
     * Precompute:
     *   n_sq = n * n  (in rax temporarily, store somewhere)
     * Actually let's think about loop structure.
     *
     * We need three nested loops over i, j, k for interior points.
     * Interior: i from 1 to n-2, j from 1 to n-2, k from 1 to n-2.
     *
     * For a given (i, j, k), the flat index is (i*n + j)*n + k = i*n^2 + j*n + k.
     *
     * Let's define:
     *   n_sq = n * n
     *   offset for (i,j,k) = i * n_sq + j * n + k
     *
     * Neighbors:
     *   (i+1,j,k): offset + n_sq
     *   (i-1,j,k): offset - n_sq
     *   (i,j+1,k): offset + n
     *   (i,j-1,k): offset - n
     *   (i,j,k+1): offset + 1
     *   (i,j,k-1): offset - 1
     *
     * The formula is:
     *   B[off] = A[off] + 0.125 * ((A[off+n_sq] - 2*A[off] + A[off-n_sq])
     *                              + (A[off+n]   - 2*A[off] + A[off-n])
     *                              + (A[off+1]   - 2*A[off] + A[off-1]))
     *
     * Simplify:
     *   = A[off] + 0.125 * (A[off+n_sq] + A[off-n_sq] + A[off+n] + A[off-n]
     *                        + A[off+1] + A[off-1] - 6*A[off])
     *   = A[off] * (1 - 0.75) + 0.125 * (A[off+n_sq] + A[off-n_sq] + A[off+n]
     *                                     + A[off-n] + A[off+1] + A[off-1])
     *   = 0.25 * A[off] + 0.125 * (A[off+n_sq] + A[off-n_sq] + A[off+n]
     *                               + A[off-n] + A[off+1] + A[off-1])
     */

    /* Compute n_sq = n * n */
    imulq   %r14, %r14          /* r14 was n, now r14 = n*n... wait, we need n later */
    /* Oops, we need n for the j-loop stride. Let me reorganize. */

    /* Let me redo: save n, compute n_sq separately */
    /* Actually, let's use different registers */
    /* r14 = n, compute n_sq in rax, but we need to store it */
    /* Let's use: r14 = n, and compute n_sq once into a variable on stack or another reg */
    /* We have rax, rcx, rdx free (rcx/rdx no longer needed as params are saved) */

    movq    %r14, %rax
    imulq   %rax, %rax          /* rax = n*n */
    movq    %rax, -8(%rbp)      /* store n_sq on stack for later use */
    /* Actually, let me just keep n_sq in a register. Let's use rcx for n_sq */
    /* Wait, we already have r12=A, r13=B, r14=n, r15=tsteps */
    /* Free: rax, rcx, rdx, rsi, rdi */
    /* Let me use rcx = n_sq */

    movq    %r14, %rcx
    imulq   %rcx, %rcx          /* rcx = n*n = n_sq */

    /*
     * Main loop: for each timestep
     * Each timestep has two phases:
     *   Phase 1: src->dst
     *   Phase 2: dst->src (swap src and dst)
     *
     * But the problem says:
     *   repeat tsteps times:
     *     for each interior point: B <- f(A)
     *     for each interior point: A <- f(B)
     *
     * So each "timestep" consists of two sweeps.
     */

    /* Precompute: 0.125 = 1/8, as double */
    /* We'll load this as a constant. 0.125 = 0x3FC0000000000000 */
    /* And 0.25 = 1/4 = 0x3FC0000000000000? No: 0.25 = 0x3FC0000000000000 */
    /* Wait: 0.25 in double: sign=0, exponent=0x3FE-0x3FF... let me compute */
    /* 0.25 = 2^-2, so exponent = 1023-2 = 1021 = 0x3FD, mantissa = 0 */
    /* So 0.25 = 0x3FD0000000000000 */
    /* 0.125 = 2^-3, exponent = 1023-3 = 1020 = 0x3FC, mantissa = 0 */
    /* So 0.125 = 0x3FC0000000000000 */

    /* Actually, let me just use these constants. I'll define them in data or use imm. */
    /* For simplicity, I'll load them from small data section or inline. */

    /* Let me set up the outer timestep loop */
    /* r15 = tsteps, we decrement it */

    /* Check if tsteps == 0 */
    cmpq    $0, %r15
    je      .Ldone

.Ltstep_loop:
    /*
     * Phase 1: src = A (r12), dst = B (r13)
     * Three nested loops: i from 1 to n-2, j from 1 to n-2, k from 1 to n-2
     */

    /* i loop: i from 1 to n-2 inclusive */
    movq    $1, %rsi            /* i = 1 */
    /* n_minus_2 = n - 2, compute once */
    movq    %r14, %rax
    subq    $2, %rax            /* rax = n - 2 */
    movq    %rax, -16(%rbp)     /* store n_minus_2 */

    .Lphase1_i:
    /* Check i <= n-2 */
    movq    -16(%rbp), %rax
    cmpq    %rsi, %rax
    jg      .Lphase1_done       /* if n-2 < i, we're done with i loop */

    /* j loop: j from 1 to n-2 inclusive */
    movq    $1, %rdi            /* j = 1 */

    .Lphase1_j:
    movq    -16(%rbp), %rax
    cmpq    %rdi, %rax
    jg      .Lphase1_next_i     /* if n-2 < j, done with j, go to next i */

    /* k loop: k from 1 to n-2 inclusive */
    movq    $1, %rbx            /* k = 1 */

    /* Compute base offset for i,j: offset_ij = i * n_sq + j * n */
    /* offset_ij = i * rcx + j * r14 */
    movq    %rsi, %rax
    imulq   %rcx, %rax          /* rax = i * n_sq */
    movq    %rdi, %rcx
    imulq   %r14, %rcx          /* rcx = j * n */
    addq    %rcx, %rax          /* rax = i*n_sq + j*n = offset_ij */

    .Lphase1_k:
    /* Check k <= n-2 */
    movq    -16(%rbp), %rax2    /* Need n_minus_2 again... let me reload */
    /* Actually, I used rax above. Let me reload n_minus_2 from stack */
    movq    -16(%rbp), %rax
    cmpq    %rbx, %rax
    jg      .Lphase1_next_j     /* if n-2 < k, done with k */

    /* offset = offset_ij + k */
    movq    %rax_ij_save, %rax  /* Hmm, I overwrote rax. Let me save offset_ij */

    /*
     * Let me restructure to save offset_ij properly.
     */

    /* I need to save offset_ij. Let me use the stack. */
    /* offset_ij is in a register... let me redo the k loop entry */

    .Lphase1_k:
    movq    -16(%rbp), %rax
    cmpq    %rbx, %rax
    jg      .Lphase1_next_j

    /* Load offset_ij from stack (we'll store it before k loop) */
    movq    -24(%rbp), %rax     /* rax = offset_ij */
    addq    %rbx, %rax          /* rax = offset = i*n_sq + j*n + k */

    /*
     * Now compute:
     *   A[off]     at A + rax*8
     *   A[off+nsq] at A + (rax + rcx_saved)*8  ... wait, rcx has n_sq? No, rcx = n_sq was in rcx but I overwrote it
     *
     * Let me re-examine: rcx = n_sq was set earlier, but I used rcx in j*n computation and overwrote it.
     * Let me save n_sq somewhere else.
     *
     * This is getting messy. Let me restart with a cleaner register allocation.
     */

    /*
     * OK, let me restart the implementation more carefully.
     * I'll write it fresh in the final answer.
     */

    jmp .Lphase1_next_k         /* temporary, will fix */

    .Lphase1_next_k:
    addq    $1, %rbx
    jmp .Lphase1_k

    .Lphase1_next_j:
    addq    $1, %rdi
    jmp .Lphase1_j

    .Lphase1_next_i:
    addq    $1, %rsi
    jmp .Lphase1_i

    .Lphase1_done:
    /* Phase 2: src = B (r13), dst = A (r12) */
    /* Same structure, just swap A and B pointers */
    /* For now, let's just swap and repeat */

    /* Swap: now src = B, dst = A */
    /* We can just swap r12 and r13 */
    xchgq   %r12, %r13

    /* Now do the same three nested loops */
    movq    $1, %rsi
    .Lphase2_i:
    movq    -16(%rbp), %rax
    cmpq    %rsi, %rax
    jg      .Lphase2_done

    movq    $1, %rdi
    .Lphase2_j:
    movq    -16(%rbp), %rax
    cmpq    %rdi, %rax
    jg      .Lphase2_next_i

    movq    $1, %rbx
    /* offset_ij = i*n_sq + j*n */
    movq    %rsi, %rax
    imulq   %rcx, %rax          /* rax = i * n_sq */
    movq    %rdi, %rcx
    imulq   %r14, %rcx          /* rcx = j * n */
    addq    %rcx, %rax
    movq    %rax, -24(%rbp)     /* save offset_ij */

    .Lphase2_k:
    movq    -16(%rbp), %rax
    cmpq    %rbx, %rax
    jg      .Lphase2_next_j

    movq    -24(%rbp), %rax
    addq    %rbx, %rax          /* rax = offset */

    /* Same computation as phase1 but with swapped pointers */
    /* For now, placeholder */
    addq    $1, %rbx
    jmp .Lphase2_k

    .Lphase2_next_j:
    addq    $1, %rdi
    jmp .Lphase2_j

    .Lphase2_next_i:
    addq    $1, %rsi
    jmp .Lphase2_i

    .Lphase2_done:
    /* Swap back for next timestep */
    xchgq   %r12, %r13

    decq    %r15
    jnz     .Ltstep_loop

    .Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
