/*
 * mvt.S - Assembly implementation of mvt kernel
 * Computes: x1 = x1 + A * y_1  and  x2 = x2 + A^T * y_2
 * A is n x n row-major matrix, x1, x2, y_1, y_2 are vectors of length n
 */

.text
.align 16
.globl mvt
.type mvt, @function

mvt:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register setup
     * ------------------------------------------------------------ */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = x1 base */
    movq    %rdx, %r13        /* r13 = x2 base */
    movq    %rcx, %r14        /* r14 = y_1 base */
    movq    %r8,  %r15        /* r15 = y_2 base */
    /* r9 already = A base */

    /* n_vec = n / 4, n_rem = n % 4 */
    movq    %rbx, %r10
    shrq    $2, %r10          /* r10 = n_vec */
    movq    %rbx, %r11
    andq    $3, %r11          /* r11 = n_rem */

    /* ============================================================
     * PHASE 1: x1 = x1 + A * y_1   (row-wise dot products)
     * ============================================================ */
    xorq    %rdi, %rdi        /* i = 0 */
    movq    %r9,  %rdx        /* row_ptr = A */

.loop_x1_outer:
    vxorpd  %ymm0, %ymm0, %ymm0   /* zero vector accumulator */

    movq    %rdx, %rcx        /* rcx = row_ptr (start of row) */
    movq    %r14, %rsi        /* rsi = y_1 base */
    movq    %r10, %r8         /* r8 = n_vec */
    testq   %r8, %r8
    jz      .x1_vector_done

.align 16
.x1_vector_loop:
    vmovupd (%rcx), %ymm1     /* load 4 doubles from A */
    vmovupd (%rsi), %ymm2     /* load 4 doubles from y_1 */
    vmulpd  %ymm2, %ymm1, %ymm1   /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $32, %rcx         /* advance by 4*8 bytes */
    addq    $32, %rsi
    decq    %r8
    jnz     .x1_vector_loop

.x1_vector_done:
    /* Horizontal sum of ymm0 -> xmm0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    /* xmm0 now holds the sum in its low 64 bits */

    /* Remainder loop (n_rem elements) - accumulate into xmm0 */
    movq    %r11, %r8
    testq   %r8, %r8
    jz      .x1_remainder_done

.align 16
.x1_remainder_loop:
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rcx
    addq    $8, %rsi
    decq    %r8
    jnz     .x1_remainder_loop

.x1_remainder_done:
    /* Update x1[i] += accumulated sum (in xmm0) */
    vmovsd  (%r12), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)

    /* Advance outer loop pointers */
    addq    $8, %r12                /* x1_ptr += 8 */
    leaq    (%rdx,%rbx,8), %rdx     /* row_ptr += n*8 */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_x1_outer

    /* ============================================================
     * PHASE 2: x2 = x2 + A^T * y_2   (outer-product style)
     * ============================================================ */
    xorq    %rdi, %rdi        /* j = 0 */
    movq    %r9,  %rdx        /* row_ptr = A */
    /* r15 already = y_2 base */

.loop_x2_outer:
    /* Broadcast y_2[j] to all lanes of ymm3 */
    vmovsd  (%r15), %xmm3
    vbroadcastsd %xmm3, %ymm3

    movq    %r13, %rsi        /* x2_ptr = x2 base */
    movq    %rdx, %rcx        /* a_ptr = row_ptr */
    movq    %r10, %r8         /* r8 = n_vec */
    testq   %r8, %r8
    jz      .x2_vector_done

.align 16
.x2_vector_loop:
    vmovupd (%rsi), %ymm0     /* load 4 x2 values */
    vmovupd (%rcx), %ymm1     /* load 4 A elements */
    vmulpd  %ymm3, %ymm1, %ymm1   /* multiply by y_2[j] */
    vaddpd  %ymm1, %ymm0, %ymm0   /* add to x2 */
    vmovupd %ymm0, (%rsi)     /* store back */
    addq    $32, %rsi         /* advance x2_ptr by 32 bytes */
    addq    $32, %rcx         /* advance a_ptr by 32 bytes */
    decq    %r8
    jnz     .x2_vector_loop

.x2_vector_done:
    /* Remainder loop (n_rem elements) */
    movq    %r11, %r8
    testq   %r8, %r8
    jz      .x2_remainder_done

.align 16
.x2_remainder_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1   /* xmm3 holds y_2[j] in low lane */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    addq    $8, %rcx
    decq    %r8
    jnz     .x2_remainder_loop

.x2_remainder_done:
    /* Advance outer loop pointers */
    addq    $8, %r15                /* y_2_ptr += 8 */
    leaq    (%rdx,%rbx,8), %rdx     /* row_ptr += n*8 */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_x2_outer

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
