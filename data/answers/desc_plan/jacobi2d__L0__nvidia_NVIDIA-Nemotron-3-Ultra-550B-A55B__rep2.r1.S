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
     *   R9  = n (matrix dimension, callee-saved)
     *   R13 = base pointer of A
     *   R14 = base pointer of B
     *   R8  = n_bytes = n * 8 (stride in bytes)
     * ---------------------------------------------------------- */
    movq    %rdi, %rbx          /* tsteps */
    movq    %rsi, %r9           /* n (save in callee-saved R9) */
    movq    %rdx, %r13          /* A */
    movq    %rcx, %r14          /* B */
    movq    %rsi, %r8
    salq    $3, %r8             /* R8 = n * 8 */

    /* ------------------------------------------------------------
     * Main loop over tsteps (RBX iterations)
     * Each iteration does two sweeps: A->B then B->A
     * ---------------------------------------------------------- */
.tsteps_loop:
    /* Sweep 1: src = A (R13), dst = B (R14) */
    movq    %r13, %rdi          /* src_base */
    movq    %r14, %rsi          /* dst_base */
    call    sweep_kernel

    /* Sweep 2: src = B (R14), dst = A (R13) */
    movq    %r14, %rdi          /* src_base */
    movq    %r13, %rsi          /* dst_base */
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
 * Inputs (per System V AMD64 calling convention):
 *   RDI = src_base (pointer to source matrix)
 *   RSI = dst_base (pointer to destination matrix)
 *   R8  = n_bytes (stride in bytes, = n * 8)
 *   R9  = n (matrix dimension)
 *   YMM0 = 0.2 (broadcast)
 * Clobbers: RAX, RCX, RDX, R10, R11, R12, R15, YMM1-YMM6, XMM1-XMM6
 * (R9, R8, RBX, R12-R15 are callee-saved but we only modify R12, R15)
 * ============================================================= */
.type sweep_kernel, @function
.align 16
sweep_kernel:
    /* ------------------------------------------------------------
     * Compute interior = n - 2
     * vec_iter = interior / 4
     * rem      = interior % 4
     * ---------------------------------------------------------- */
    movq    %r9, %rax           /* n */
    subq    $2, %rax            /* interior = n - 2 */
    testq   %rax, %rax
    jle     .sweep_done         /* n < 3 shouldn't happen per spec */

    /* vec_iter in R15, rem in R12 */
    movq    %rax, %r15
    shrq    $2, %r15            /* vec_iter = interior / 4 */
    andq    $3, %rax            /* rem = interior % 4 */
    movq    %rax, %r12          /* save rem in R12 */

    /* ------------------------------------------------------------
     * Row loop: i = 1 .. n-2
     * Initialize pointers for i=1:
     *   src_row_up    = src_base + 0 * n_bytes
     *   src_row_curr  = src_base + 1 * n_bytes
     *   src_row_down  = src_base + 2 * n_bytes
     *   dst_row_curr  = dst_base + 1 * n_bytes
     * Row counter in R11 (callee-saved, but we're leaf function;
     * jacobi2d saves R11 so we can use it freely)
     * ---------------------------------------------------------- */
    movq    %rdi, %r10          /* R10 = src_row_up = src_base */
    leaq    (%rdi,%r8), %rdx    /* RDX = src_row_curr = src_base + n_bytes */
    leaq    (%rdx,%r8), %rcx    /* RCX = src_row_down = src_base + 2*n_bytes */
    leaq    (%rsi,%r8), %rax    /* RAX = dst_row_curr = dst_base + n_bytes */

    movq    %r9, %r11           /* R11 = row counter = n */
    subq    $2, %r11            /* R11 = n-2 = number of interior rows */

.row_loop:
    /* ------------------------------------------------------------
     * Column loop for current row
     * col_offset = byte offset for j, starts at 8 (j=1)
     * Use R12 for column offset (rem is saved in stack or we reuse R12 after)
     * Actually rem is in R12, but we need it after vector loop.
     * Let's use R13 for column offset (free, callee-saved but OK for leaf).
     * Better: use RCX for column offset? RCX is src_row_down.
     * Use R14? R14 is free. Let's use R14 for column offset.
     * ---------------------------------------------------------- */
    movq    $8, %r14            /* column byte offset for j=1 (1*8) */
    movq    %r15, %rax          /* vec_iter */

    testq   %rax, %rax
    jz      .scalar_loop        /* no full vectors */

.vector_loop:
    /* Load 4 doubles from src_row_curr (center) at offset R14 */
    vmovupd (%rdx,%r14), %ymm2          /* center: j .. j+3 */
    /* Load left: j-1 .. j+2 */
    vmovupd -8(%rdx,%r14), %ymm1
    /* Load right: j+1 .. j+4 */
    vmovupd 8(%rdx,%r14), %ymm3
    /* Load up: same columns j .. j+3 */
    vmovupd (%r10,%r14), %ymm4
    /* Load down: same columns j .. j+3 */
    vmovupd (%rcx,%r14), %ymm5

    /* Sum: center + left + right + up + down */
    vaddpd  %ymm1, %ymm2, %ymm6         /* center + left */
    vaddpd  %ymm3, %ymm6, %ymm6         /* + right */
    vaddpd  %ymm4, %ymm6, %ymm6         /* + up */
    vaddpd  %ymm5, %ymm6, %ymm6         /* + down */

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm6, %ymm6

    /* Store to destination row */
    vmovupd %ymm6, (%rax,%r14)

    /* Advance to next 4 columns */
    addq    $32, %r14           /* 4 * 8 = 32 bytes */
    decq    %rax
    jnz     .vector_loop

    /* ------------------------------------------------------------
     * Scalar remainder loop (rem = 0..3)
     * R14 already points to next j after vector loop
     * ---------------------------------------------------------- */
.scalar_loop:
    movq    %r12, %rax          /* rem (0..3) */
    testq   %rax, %rax
    jz      .row_done

.scalar_loop_body:
    /* Load scalars using XMM registers (low 64 bits) */
    vmovsd  -8(%rdx,%r14), %xmm1      /* left */
    vmovsd  (%rdx,%r14), %xmm2        /* center */
    vmovsd  8(%rdx,%r14), %xmm3       /* right */
    vmovsd  (%r10,%r14), %xmm4        /* up */
    vmovsd  (%rcx,%r14), %xmm5        /* down */

    vaddsd  %xmm1, %xmm2, %xmm6       /* center + left */
    vaddsd  %xmm3, %xmm6, %xmm6       /* + right */
    vaddsd  %xmm4, %xmm6, %xmm6       /* + up */
    vaddsd  %xmm5, %xmm6, %xmm6       /* + down */

    vmulsd  %xmm0, %xmm6, %xmm6       /* * 0.2 */

    vmovsd  %xmm6, (%rax,%r14)        /* store */

    addq    $8, %r14
    decq    %rax
    jnz     .scalar_loop_body

.row_done:
    /* ------------------------------------------------------------
     * Advance to next row (increment all row pointers by n_bytes)
     * ---------------------------------------------------------- */
    addq    %r8, %r10               /* src_row_up += n_bytes */
    addq    %r8, %rdx               /* src_row_curr += n_bytes */
    addq    %r8, %rcx               /* src_row_down += n_bytes */
    addq    %r8, %rax               /* dst_row_curr += n_bytes */

    decq    %r11                    /* decrement row counter */
    jnz     .row_loop

.sweep_done:
    ret
