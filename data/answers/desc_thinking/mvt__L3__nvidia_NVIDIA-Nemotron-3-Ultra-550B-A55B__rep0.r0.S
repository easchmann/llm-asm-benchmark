.section .text
.globl mvt
.type mvt, @function
.p2align 4
mvt:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save parameters in callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* x1 */
    movq    %rdx, %rbx        /* x2 */
    movq    %rcx, %r14        /* y_1 */
    movq    %r8,  %rbp        /* y_2 */
    movq    %r9,  %r15        /* A */

    /* row_stride = n * 8 */
    movq    %r12, %r10
    shlq    $3, %r10

    /* ------------------------------------------------------------
     * Part 1: x1 += A * y_1
     * ---------------------------------------------------------- */
    xorq    %rdi, %rdi                /* i = 0 */
    movq    %r15, %rsi                /* row_ptr = A */

.L_outer_x1:
    cmpq    %r12, %rdi
    jge     .L_done_x1

    vxorpd  %ymm0, %ymm0, %ymm0       /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3       /* scalar accumulator for remainder */

    xorq    %rcx, %rcx                /* j = 0 */

.L_inner_x1:
    cmpq    %r12, %rcx
    jge     .L_inner_done_x1

    /* Check if at least 4 elements remain */
    leaq    4(%rcx), %rax
    cmpq    %r12, %rax
    jg      .L_inner_scalar_x1

    /* Vectorized body: process 4 doubles */
    vmovupd (%rsi,%rcx,8), %ymm1      /* A[i*n + j] */
    vmovupd (%r14,%rcx,8), %ymm2      /* y_1[j] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .L_inner_x1

.L_inner_scalar_x1:
    cmpq    %r12, %rcx
    jge     .L_inner_done_x1

    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%r14,%rcx,8), %xmm1
    addsd   %xmm1, %xmm3

    incq    %rcx
    jmp     .L_inner_scalar_x1

.L_inner_done_x1:
    /* Horizontal sum of 4 lanes in ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0[0] = sum of 4 lanes */

    addsd   %xmm3, %xmm0              /* add scalar remainder */

    /* x1[i] += sum */
    vmovsd  (%r13,%rdi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)

    incq    %rdi
    addq    %r10, %rsi                /* next row */
    jmp     .L_outer_x1

.L_done_x1:

    /* ------------------------------------------------------------
     * Part 2: x2 += A^T * y_2
     * ---------------------------------------------------------- */
    /* Tile size = 4 (one YMM register) */
    xorq    %rdi, %rdi                /* i_tile = 0 */
    movq    %r12, %r11
    andq    $-4, %r11                 /* r11 = n & ~3 */

.L_tile_loop_x2:
    cmpq    %r11, %rdi
    jge     .L_tile_done_x2

    /* Load tile of x2 into accumulator */
    vmovupd (%rbx,%rdi,8), %ymm0

    xorq    %rcx, %rcx                /* j = 0 */
    movq    %r15, %rsi                /* row_ptr = A */

.L_inner_tile_x2:
    cmpq    %r12, %rcx
    jge     .L_inner_tile_done_x2

    /* Broadcast y_2[j] */
    vmovsd  (%rbp,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Load 4 elements from current row at column i_tile */
    vmovupd (%rsi,%rdi,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rcx
    addq    %r10, %rsi                /* next row */
    jmp     .L_inner_tile_x2

.L_inner_tile_done_x2:
    /* Store updated tile back to x2 */
    vmovupd %ymm0, (%rbx,%rdi,8)

    addq    $4, %rdi
    jmp     .L_tile_loop_x2

.L_tile_done_x2:
    /* Handle remaining 1-3 elements (scalar) */
    movq    %r11, %rdi                /* i = n & ~3 */

.L_rem_loop_x2:
    cmpq    %r12, %rdi
    jge     .L_done_x2

    vxorpd  %xmm0, %xmm0, %xmm0       /* scalar accumulator */

    xorq    %rcx, %rcx                /* j = 0 */
    movq    %r15, %rsi                /* row_ptr = A */

.L_rem_inner_x2:
    cmpq    %r12, %rcx
    jge     .L_rem_inner_done_x2

    movsd   (%rbp,%rcx,8), %xmm1      /* y_2[j] */
    movsd   (%rsi,%rdi,8), %xmm2      /* A[j*n + i] */
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rcx
    addq    %r10, %rsi                /* next row */
    jmp     .L_rem_inner_x2

.L_rem_inner_done_x2:
    /* x2[i] += accumulator */
    addsd   (%rbx,%rdi,8), %xmm0
    movsd   %xmm0, (%rbx,%rdi,8)

    incq    %rdi
    jmp     .L_rem_loop_x2

.L_done_x2:

    vzeroupper

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
