.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ----------------------------------------------------------*/
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument setup (System V AMD64):
     *   RDI = tsteps
     *   RSI = n
     *   RDX = A
     *   RCX = B
     * ----------------------------------------------------------*/
    movq    %rdi, %rbx            /* RBX = tsteps (outer loop counter) */
    movq    %rsi, %r12            /* R12 = n */
    movq    %rdx, %r13            /* R13 = base address of A */
    movq    %rcx, %r14            /* R14 = base address of B */

    /* ------------------------------------------------------------
     * Precompute constants
     * ----------------------------------------------------------*/
    movq    %r12, %r15            /* R15 = n */
    salq    $3, %r15              /* R15 = n * 8 (row stride in bytes) */

    movq    %r12, %rbp            /* RBP = n */
    subq    $2, %rbp              /* RBP = n - 2 (interior dimension) */

    /* Load constant 0.2 into YMM15 (broadcast to all 4 lanes) */
    /* Use vmovupd to avoid alignment faults if .rodata is only 16-byte aligned */
    vmovupd const_0_2(%rip), %ymm15

    /* ------------------------------------------------------------
     * Outer loop over tsteps
     * ----------------------------------------------------------*/
.outer_loop:
    /* ---------- Kernel 1: src = A (R13), dst = B (R14) ---------- */
    movq    %r13, %rsi            /* RSI = src base */
    movq    %r14, %rdi            /* RDI = dst base */
    call    .stencil_kernel

    /* ---------- Kernel 2: src = B (R14), dst = A (R13) ---------- */
    movq    %r14, %rsi            /* RSI = src base */
    movq    %r13, %rdi            /* RDI = dst base */
    call    .stencil_kernel

    /* Decrement tsteps and loop */
    decq    %rbx
    jnz     .outer_loop

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

/* ============================================================
 * Stencil kernel: computes one Jacobi half-step
 * Input:  RSI = source matrix base
 *         RDI = destination matrix base
 * Uses (preserved across call): RBX, RBP, R12, R13, R14, R15, YMM15
 * Clobbers: RAX, RCX, RDX, R8, R9, R10, R11, YMM0-YMM5
 * ============================================================*/
.stencil_kernel:
    /* Initialize row pointers for i = 1:
     *   R8 = src row 0 (up)
     *   R9 = src row 1 (center)
     *   R10 = src row 2 (down)
     *   R11 = dst row 1
     */
    movq    %rsi, %r8             /* up = row 0 */
    movq    %rsi, %r9
    addq    %r15, %r9             /* center = row 1 */
    movq    %rsi, %r10
    addq    %r15, %r10
    addq    %r15, %r10            /* down = row 2 */
    movq    %rdi, %r11
    addq    %r15, %r11            /* dst = row 1 */

    movq    $1, %rax              /* RAX = i = 1 */

.row_loop:
    /* --------------------------------------------------------
     * Vectorized column loop: process 4 columns at a time
     * j = 1, 5, 9, ... (byte offset 8, 40, 72, ...)
     * ------------------------------------------------------*/
    movq    %rbp, %rcx            /* RCX = n-2 */
    shrq    $2, %rcx              /* RCX = (n-2) / 4 (number of vector groups) */
    testq   %rcx, %rcx
    jz      .scalar_loop          /* No full vector groups */

    movq    $8, %rdx              /* RDX = byte offset for j=1 (column 1) */

.vector_loop:
    /* Load 5-point stencil:
     *   up_center    = src[i-1][j..j+3]     -> [R8 + RDX]
     *   center_left  = src[i][j-1..j+2]     -> [R9 + RDX - 8]
     *   center_center= src[i][j..j+3]       -> [R9 + RDX]
     *   center_right = src[i][j+1..j+4]     -> [R9 + RDX + 8]
     *   down_center  = src[i+1][j..j+3]     -> [R10 + RDX]
     */
    vmovupd (%r8,%rdx), %ymm0           /* up_center */
    vmovupd -8(%r9,%rdx), %ymm1         /* center_left */
    vmovupd (%r9,%rdx), %ymm2           /* center_center */
    vmovupd 8(%r9,%rdx), %ymm3          /* center_right */
    vmovupd (%r10,%rdx), %ymm4          /* down_center */

    /* Sum: center_center + center_left + center_right + up_center + down_center */
    vaddpd  %ymm1, %ymm2, %ymm5         /* YMM5 = center + left */
    vaddpd  %ymm3, %ymm5, %ymm5         /* YMM5 += right */
    vaddpd  %ymm0, %ymm5, %ymm5         /* YMM5 += up */
    vaddpd  %ymm4, %ymm5, %ymm5         /* YMM5 += down */

    /* Multiply by 0.2 */
    vmulpd  %ymm15, %ymm5, %ymm5        /* YMM5 *= 0.2 */

    /* Store to dst[i][j..j+3] */
    vmovupd %ymm5, (%r11,%rdx)

    /* Next group: j += 4 -> offset += 32 */
    addq    $32, %rdx
    decq    %rcx
    jnz     .vector_loop

    /* --------------------------------------------------------
     * Scalar remainder loop: process remaining 0-3 columns
     * ------------------------------------------------------*/
.scalar_loop:
    movq    %rbp, %rcx            /* RCX = n-2 */
    andq    $3, %rcx              /* RCX = (n-2) % 4 */
    testq   %rcx, %rcx
    jz      .next_row             /* No remainder */

.scalar_loop_body:
    /* Load scalar elements (low 64 bits of XMM registers) */
    vmovsd  (%r8,%rdx), %xmm0           /* up_center */
    vmovsd  (%r9,%rdx), %xmm1           /* center_center */
    vmovsd  -8(%r9,%rdx), %xmm2         /* center_left */
    vmovsd  8(%r9,%rdx), %xmm3          /* center_right */
    vmovsd  (%r10,%rdx), %xmm4          /* down_center */

    /* Sum */
    vaddsd  %xmm2, %xmm1, %xmm5         /* center + left */
    vaddsd  %xmm3, %xmm5, %xmm5         /* + right */
    vaddsd  %xmm0, %xmm5, %xmm5         /* + up */
    vaddsd  %xmm4, %xmm5, %xmm5         /* + down */

    /* Multiply by 0.2 (low 64 bits of YMM15) */
    vmulsd  %xmm15, %xmm5, %xmm5

    /* Store */
    vmovsd  %xmm5, (%r11,%rdx)

    /* Next column */
    addq    $8, %rdx
    decq    %rcx
    jnz     .scalar_loop_body

.next_row:
    /* Advance row pointers by one stride */
    addq    %r15, %r8             /* up += stride */
    addq    %r15, %r9             /* center += stride */
    addq    %r15, %r10            /* down += stride */
    addq    %r15, %r11            /* dst += stride */

    /* Next row: i++ */
    incq    %rax
    cmpq    %rbp, %rax            /* Compare i with n-2 */
    jle     .row_loop             /* Loop while i <= n-2 */

    ret

.size .stencil_kernel, .-.stencil_kernel
