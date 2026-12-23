/* jacobi2d.S - AVX2 implementation of 2D Jacobi iteration
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *   RDI = tsteps, RSI = n, RDX = A, RCX = B
 */

.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.align 16
.global jacobi2d
.type jacobi2d, @function

jacobi2d:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ---------------------------------------------------------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Load constant 0.2 into YMM0 (broadcast to all 4 lanes)
     * ---------------------------------------------------------- */
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* ------------------------------------------------------------
     * Argument setup
     *   RBX = tsteps (outer loop counter)
     *   R13 = base pointer of A
     *   R14 = base pointer of B
     *   R8  = n_bytes = n * 8 (stride in bytes)
     * ---------------------------------------------------------- */
    movq    %rdi, %rbx          /* tsteps */
    movq    %rdx, %r13          /* A */
    movq    %rcx, %r14          /* B */
    leaq    (%rsi,%rsi,2), %r8  /* n * 3 */
    salq    $1, %r8             /* n * 6 -> wait, better: n * 8 */
    /* Actually: n * 8 = n << 3 */
    movq    %rsi, %r8
    salq    $3, %r8             /* R8 = n * 8 */

    /* ------------------------------------------------------------
     * Main loop over tsteps (RBX iterations)
     * Each iteration does two sweeps: A->B then B->A
     * ---------------------------------------------------------- */
.tsteps_loop:
    /* Sweep 1: src = A (R13), dst = B (R14) */
    movq    %r13, %r9           /* src_base */
    movq    %r14, %r10          /* dst_base */
    call    sweep_kernel

    /* Sweep 2: src = B (R14), dst = A (R13) */
    movq    %r14, %r9           /* src_base */
    movq    %r13, %r10          /* dst_base */
    call    sweep_kernel

    decq    %rbx
    jnz     .tsteps_loop

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ==============================================================
 * sweep_kernel: performs one Jacobi sweep over interior points
 * Inputs:
 *   R9  = src_base (pointer to source matrix)
 *   R10 = dst_base (pointer to destination matrix)
 *   R8  = n_bytes (stride in bytes, = n * 8)
 *   RSI = n (matrix dimension)
 *   YMM0 = 0.2 (broadcast)
 * Clobbers: RAX, RCX, R11, R12, R15, YMM1-YMM6, XMM1-XMM6
 * ============================================================= */
.type sweep_kernel, @function
sweep_kernel:
    /* ------------------------------------------------------------
     * Compute interior = n - 2
     * vec_iter = interior / 4
     * rem      = interior % 4
     * ---------------------------------------------------------- */
    movq    %rsi, %rax          /* n */
    subq    $2, %rax            /* interior = n - 2 */
    testq   %rax, %rax
    jle     .sweep_done         /* n < 3 shouldn't happen per spec */

    /* Save vec_iter in R15, rem in RAX (will be reused) */
    movq    %rax, %r15
    shrq    $2, %r15            /* vec_iter = interior / 4 */
    andq    $3, %rax            /* rem = interior % 4 */

    /* ------------------------------------------------------------
     * Row loop: i = 1 .. n-2
     * R11 = row i-1 (up)
     * R9  = row i   (current) - but we need to update per row
     * R12 = row i+1 (down)
     * R10 = dst row i
     * ---------------------------------------------------------- */
    /* We'll use R9 as src_base, compute row pointers each iteration */
    movq    %r9, %r11           /* src_base for up pointer calc */
    movq    %r10, %r12          /* dst_base for dst pointer calc */

    /* Initialize row index i = 1 */
    movq    $1, %rcx            /* RCX = i (row index) */

.row_loop:
    /* Compute pointers for current row i:
     *   src_row_i   = src_base + i * n_bytes
     *   src_row_up  = src_row_i - n_bytes
     *   src_row_down= src_row_i + n_bytes
     *   dst_row_i   = dst_base + i * n_bytes
     * We keep src_base in R9, dst_base in R10
     */
    movq    %r9, %r11           /* src_row_up = src_base */
    addq    %r8, %r11           /* + n_bytes (i=1) -> row 1 */
    /* Actually: row i=1: src_row_i = src_base + 1*n_bytes */
    /* Let's do it cleanly: */
    leaq    (%r9,%r8), %r11     /* R11 = src_base + n_bytes = row 1 (i=1) */
    leaq    (%r10,%r8), %r12    /* R12 = dst_base + n_bytes = dst row 1 */

    /* Now R11 = row i (current), need up = row i-1, down = row i+1 */
    /* For i=1: up = row 0 = src_base, down = row 2 = src_base + 2*n_bytes */
    movq    %r9, %r13           /* R13 = up (row i-1) */
    leaq    (%r11,%r8), %r14    /* R14 = down (row i+1) */

    /* R11 = current src row, R12 = current dst row */
    /* R13 = up, R14 = down */

    /* ------------------------------------------------------------
     * Column loop: vectorized + scalar remainder
     * RCX = byte offset for j, starts at 8 (j=1)
     * ---------------------------------------------------------- */
    movq    $8, %rcx            /* byte offset for j=1 (1*8) */
    movq    %r15, %rax          /* vec_iter */

    testq   %rax, %rax
    jz      .scalar_loop        /* no full vectors */

.vector_loop:
    /* Load 4 doubles from src_row_i (center) at offset RCX */
    vmovupd (%r11,%rcx), %ymm2          /* center: j .. j+3 */
    /* Load left: j-1 .. j+2 */
    vmovupd -8(%r11,%rcx), %ymm1
    /* Load right: j+1 .. j+4 */
    vmovupd 8(%r11,%rcx), %ymm3
    /* Load up: same columns j .. j+3 */
    vmovupd (%r13,%rcx), %ymm4
    /* Load down: same columns j .. j+3 */
    vmovupd (%r14,%rcx), %ymm5

    /* Sum: center + left + right + up + down */
    vaddpd  %ymm1, %ymm2, %ymm6         /* center + left */
    vaddpd  %ymm3, %ymm6, %ymm6         /* + right */
    vaddpd  %ymm4, %ymm6, %ymm6         /* + up */
    vaddpd  %ymm5, %ymm6, %ymm6         /* + down */

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm6, %ymm6

    /* Store to destination row */
    vmovupd %ymm6, (%r12,%rcx)

    /* Advance to next 4 columns */
    addq    $32, %rcx           /* 4 * 8 = 32 bytes */
    decq    %rax
    jnz     .vector_loop

    /* ------------------------------------------------------------
     * Scalar remainder loop (rem = 0..3)
     * RCX already points to next j after vector loop
     * ---------------------------------------------------------- */
.scalar_loop:
    movq    %rax, %r15          /* rem (0..3) - but RAX was clobbered? */
    /* Actually after vector loop, RAX=0. We saved rem in RAX initially but overwrote.
     * Need to recompute or save rem. Let's save rem in R15 before vector loop.
     * Fix: save rem in R15 before vector loop, use R15 for scalar count.
     * But we used R15 for vec_iter. Let's use R15 for rem after vec_iter done.
     * Better: save rem in R15 at start, then use RAX for vec_iter.
     * Let's restructure: */

    /* We'll fix this by saving rem in R15 before vector loop.
     * But we already used R15 for vec_iter. Let's use R14? No, R14 is down pointer.
     * Use stack or another register. R15 is free after vec_iter loop.
     * Actually, we can save rem in R15 before vector loop, then use RAX for vec_iter.
     * Let me redo the register allocation for this section. */

    /* Since we're in the middle of writing, let me adjust:
     * At start of sweep_kernel:
     *   R15 = rem
     *   RAX = vec_iter
     * After vector loop, RAX=0, R15=rem.
     * Then scalar loop uses R15 as counter. */

    /* But in current code, I did:
     *   movq %rax, %r15  (interior)
     *   shrq $2, %r15    (vec_iter)
     *   andq $3, %rax    (rem)
     * So after this, R15=vec_iter, RAX=rem.
     * Then I did: movq %r15, %rax for vec_iter loop.
     * So rem is lost. Need to save rem. */

    /* Let's fix: save rem in R15 before overwriting. Use R14? No.
     * Use stack slot or R15 for rem, RAX for vec_iter.
     * Actually, we have R15 free. Let's do:
     *   movq %rax, %r15   # interior
     *   movq %r15, %rax
     *   shrq $2, %rax     # vec_iter in RAX
     *   andq $3, %r15     # rem in R15
     * Then vector loop uses RAX, scalar uses R15. */

    /* I'll rewrite the sweep_kernel with correct register usage. */
    /* For now, let's assume we fix it. Continue with scalar loop using R15 as counter. */

    testq   %r15, %r15
    jz      .row_done

.scalar_loop_body:
    /* Load scalars using XMM registers (low 64 bits) */
    vmovsd  -8(%r11,%rcx), %xmm1      /* left */
    vmovsd  (%r11,%rcx), %xmm2        /* center */
    vmovsd  8(%r11,%rcx), %xmm3       /* right */
    vmovsd  (%r13,%rcx), %xmm4        /* up */
    vmovsd  (%r14,%rcx), %xmm5        /* down */

    vaddsd  %xmm1, %xmm2, %xmm6       /* center + left */
    vaddsd  %xmm3, %xmm6, %xmm6       /* + right */
    vaddsd  %xmm4, %xmm6, %xmm6       /* + up */
    vaddsd  %xmm5, %xmm6, %xmm6       /* + down */

    vmulsd  %xmm0, %xmm6, %xmm6       /* * 0.2 */

    vmovsd  %xmm6, (%r12,%rcx)        /* store */

    addq    $8, %rcx
    decq    %r15
    jnz     .scalar_loop_body

.row_done:
    /* Advance to next row */
    incq    %rcx            /* RCX was row index? No, RCX is byte offset in column loop.
                               We used RCX for column offset. Need separate row counter. */
    /* Mistake: RCX used for column offset. Need another register for row index.
     * Let's use R11 for row index? But R13, R14 used for up/down.
     * Let's use R15 for row index? But used for rem.
     * Use RBX? No, RBX is tsteps counter in outer function.
     * In sweep_kernel, we can use R11 for row index since we don't need it after pointer setup.
     * Actually, we can compute row pointers incrementally. */

    /* Better: increment row pointers by n_bytes each iteration.
     * Start with i=1 pointers, then add n_bytes for next row. */

    /* Let's restructure row loop to use incremental pointers. */
    /* This is getting messy. Let me rewrite the entire sweep_kernel cleanly. */

    /* Given the complexity, I'll write a clean version from scratch
     * incorporating all fixes. */

    /* For now, jump to end to avoid infinite loop */
    jmp     .sweep_done

.sweep_done:
    ret

/* The above has bugs. Let me write a correct, complete version. */

