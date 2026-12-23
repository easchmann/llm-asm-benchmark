.section .text
.globl mvt
.type mvt, @function
mvt:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register assignment (System V AMD64 ABI):
     *   RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
     * Callee-saved copies:
     *   R12 = n
     *   R13 = row stride in bytes (n * 8)
     *   R14 = y_1
     *   R15 = A
     *   RBP = vector loop limit (n rounded down to multiple of 4)
     *   RSI = x1 (preserved)
     *   RDX = x2 (preserved)
     *   R8  = y_2 (preserved, caller-saved but not clobbered)
     * ------------------------------------------------------------ */
    movq    %rdi, %r12                /* R12 = n */
    leaq    (,%rdi,8), %r13           /* R13 = n * 8 (row stride in bytes) */
    movq    %rcx, %r14                /* R14 = y_1 */
    movq    %r9,  %r15                /* R15 = A */

    /* Compute vector loop limit: n & ~3 (largest multiple of 4 ≤ n) */
    movq    %r12, %rbp
    andq    $-4, %rbp                 /* RBP = n & ~3 */

    /* ============================================================
     * Part 1: x1 += A * y_1   (row-major access to A)
     * Outer loop over i (RBX), inner vector loop over j (R10)
     * ============================================================ */
    xorq    %rbx, %rbx                /* i = 0 */
.loop_i1:
    cmpq    %r12, %rbx
    jge     .done_i1

    /* A_row = A + i * stride */
    movq    %rbx, %rax
    imulq   %r13, %rax                /* rax = i * stride */
    addq    %r15, %rax                /* rax = A + i*stride */

    vxorpd  %ymm0, %ymm0, %ymm0       /* vector accumulator = 0 */

    xorq    %r10, %r10                /* j = 0 */
.loop_j1_vec:
    cmpq    %rbp, %r10                /* while j < vector_limit */
    jge     .cleanup_j1

    vmovupd (%r14,%r10,8), %ymm1      /* load 4 y_1 elements */
    vmovupd (%rax,%r10,8), %ymm2      /* load 4 A elements */
    vmulpd  %ymm2, %ymm1, %ymm1       /* ymm1 = y_1 * A */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */

    addq    $4, %r10
    jmp     .loop_j1_vec

.cleanup_j1:
    /* Horizontal sum of YMM0 -> XMM0 (low 64 bits hold total) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    /* Scalar remainder for j = r10 .. n-1 */
    movq    %r10, %r11
.scalar_j1:
    cmpq    %r12, %r11
    jge     .end_scalar_j1

    movsd   (%r14,%r11,8), %xmm1
    movsd   (%rax,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r11
    jmp     .scalar_j1
.end_scalar_j1:

    /* Add accumulated sum to x1[i] */
    addsd   (%rsi,%rbx,8), %xmm0
    movsd   %xmm0, (%rsi,%rbx,8)

    incq    %rbx
    jmp     .loop_i1
.done_i1:

    /* ============================================================
     * Part 2: x2 += A^T * y_2   (column-major access to A)
     * Loops swapped: outer j (RBX), inner vector loop over i (R10)
     * ============================================================ */
    xorq    %rbx, %rbx                /* j = 0 */
.loop_j2:
    cmpq    %r12, %rbx
    jge     .done_j2

    /* Broadcast y_2[j] to all lanes of YMM0 */
    vbroadcastsd (%r8,%rbx,8), %ymm0

    /* A_row = A + j * stride */
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %r15, %rax                /* rax = A + j*stride */

    xorq    %r10, %r10                /* i = 0 */
.loop_i2_vec:
    cmpq    %rbp, %r10                /* while i < vector_limit */
    jge     .cleanup_i2

    vmovupd (%rdx,%r10,8), %ymm1      /* load 4 x2 elements */
    vmovupd (%rax,%r10,8), %ymm2      /* load 4 A elements (row j) */
    vmulpd  %ymm0, %ymm2, %ymm2       /* ymm2 = y_2[j] * A */
    vaddpd  %ymm2, %ymm1, %ymm1       /* ymm1 = x2 + ... */
    vmovupd %ymm1, (%rdx,%r10,8)      /* store back */

    addq    $4, %r10
    jmp     .loop_i2_vec

.cleanup_i2:
    /* Scalar remainder for i = r10 .. n-1 */
    movq    %r10, %r11
.scalar_i2:
    cmpq    %r12, %r11
    jge     .end_scalar_i2

    movsd   (%rdx,%r11,8), %xmm1
    movsd   (%rax,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2              /* xmm0 holds y_2[j] in low lane */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx,%r11,8)
    incq    %r11
    jmp     .scalar_i2
.end_scalar_i2:

    incq    %rbx
    jmp     .loop_j2
.done_j2:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
