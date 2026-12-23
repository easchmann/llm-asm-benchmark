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
     * Prologue: save callee-saved registers (RBX, R12-R15, RBP)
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
     * Argument setup into callee-saved registers
     *   RBX  = tsteps
     *   R12  = n
     *   R13  = n_bytes = n * 8
     *   R14  = A (base pointer)
     *   R15  = B (base pointer)
     * ---------------------------------------------------------- */
    movq    %rdi, %rbx          /* tsteps */
    movq    %rsi, %r12          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */
    movq    %rsi, %r13
    salq    $3, %r13            /* R13 = n * 8 */

    /* ------------------------------------------------------------
     * Main loop over tsteps (RBX iterations)
     * Each iteration does two sweeps: A->B then B->A
     * ---------------------------------------------------------- */
.tsteps_loop:
    /* Sweep 1: src = A (R14), dst = B (R15) */
    movq    %r14, %rdi          /* src_base */
    movq    %r15, %rsi          /* dst_base */
    movq    %r12, %rdx          /* n */
    movq    %r13, %rcx          /* n_bytes */
    call    sweep_kernel

    /* Sweep 2: src = B (R15), dst = A (R14) */
    movq    %r15, %rdi          /* src_base */
    movq    %r14, %rsi          /* dst_base */
    movq    %r12, %rdx          /* n */
    movq    %r13, %rcx          /* n_bytes */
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
 * Inputs (System V AMD64 calling convention):
 *   RDI = src_base
 *   RSI = dst_base
 *   RDX = n
 *   RCX = n_bytes (stride in bytes, = n * 8)
 *   YMM0 = 0.2 (broadcast, caller-saved but preserved by convention here)
 * Clobbers: caller-saved registers (RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11,
 *           YMM1-YMM6, XMM1-XMM6)
 * Preserves: callee-saved registers (RBX, RBP, R12-R15) via push/pop.
 * ============================================================= */
.type sweep_kernel, @function
.align 16
sweep_kernel:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers we will use (R12-R15, RBP)
     * Also aligns stack to 16 bytes (5 pushes = 40 bytes, entry rsp=8mod16 -> 48mod16=0)
     * ---------------------------------------------------------- */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Compute interior = n - 2
     * vec_iter = interior / 4
     * rem      = interior % 4
     * ---------------------------------------------------------- */
    movq    %rdx, %rax          /* n */
    subq    $2, %rax            /* interior = n - 2 */
    jle     .sweep_done         /* n < 3 (should not happen per spec) */

    movq    %rax, %r12
    shrq    $2, %r12            /* R12 = vec_iter = interior / 4 */
    andq    $3, %rax
    movq    %rax, %r13          /* R13 = rem = interior % 4 */

    /* ------------------------------------------------------------
     * Initialize row pointers for i = 1
     *   R10 = src_row_up    = src_base
     *   R11 = src_row_curr  = src_base + n_bytes
     *   R8  = src_row_down  = src_base + 2*n_bytes
     *   R9  = dst_row_curr  = dst_base + n_bytes
     *   R15 = row_counter   = n - 2
     * ---------------------------------------------------------- */
    movq    %rdi, %r10                      /* src_row_up */
    leaq    (%rdi,%rcx), %r11               /* src_row_curr */
    leaq    (%r11,%rcx), %r8                /* src_row_down */
    leaq    (%rsi,%rcx), %r9                /* dst_row_curr */

    movq    %rdx, %r15
    subq    $2, %r15                        /* R15 = n-2 */

.row_loop:
    /* ------------------------------------------------------------
     * Column loop for current row
     * R14 = column byte offset (starts at 8 for j=1)
     * RAX = vec_iter counter
     * ---------------------------------------------------------- */
    movq    $8, %r14
    movq    %r12, %rax

    testq   %rax, %rax
    jz      .scalar_loop

.vector_loop:
    /* Load 4 doubles (256 bits) from source rows */
    vmovupd (%r11,%r14), %ymm2          /* center: j .. j+3 */
    vmovupd -8(%r11,%r14), %ymm1        /* left:   j-1 .. j+2 */
    vmovupd 8(%r11,%r14), %ymm3         /* right:  j+1 .. j+4 */
    vmovupd (%r10,%r14), %ymm4          /* up:     j .. j+3 */
    vmovupd (%r8,%r14), %ymm5           /* down:   j .. j+3 */

    /* Sum = center + left + right + up + down */
    vaddpd  %ymm1, %ymm2, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm6, %ymm6

    /* Store to destination row */
    vmovupd %ymm6, (%r9,%r14)

    /* Advance to next 4 columns */
    addq    $32, %r14
    decq    %rax
    jnz     .vector_loop

    /* ------------------------------------------------------------
     * Scalar remainder loop (rem = 0..3)
     * R14 already points to next j after vector loop
     * ---------------------------------------------------------- */
.scalar_loop:
    movq    %r13, %rax          /* rem */
    testq   %rax, %rax
    jz      .row_done

.scalar_loop_body:
    vmovsd  -8(%r11,%r14), %xmm1      /* left */
    vmovsd  (%r11,%r14), %xmm2        /* center */
    vmovsd  8(%r11,%r14), %xmm3       /* right */
    vmovsd  (%r10,%r14), %xmm4        /* up */
    vmovsd  (%r8,%r14), %xmm5         /* down */

    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6

    vmulsd  %xmm0, %xmm6, %xmm6

    vmovsd  %xmm6, (%r9,%r14)

    addq    $8, %r14
    decq    %rax
    jnz     .scalar_loop_body

.row_done:
    /* ------------------------------------------------------------
     * Advance all row pointers by n_bytes (RCX) for next row
     * ---------------------------------------------------------- */
    addq    %rcx, %r10
    addq    %rcx, %r11
    addq    %rcx, %r8
    addq    %rcx, %r9

    decq    %r15
    jnz     .row_loop

.sweep_done:
    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
.size sweep_kernel, .-sweep_kernel
