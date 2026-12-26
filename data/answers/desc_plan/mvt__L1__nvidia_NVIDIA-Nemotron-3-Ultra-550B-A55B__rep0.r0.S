#include <asm/asm.h>

.text
.global mvt
.type mvt, @function

mvt:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
     * RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
     */
    movq    %rdi, %rbx        /* n */
    movq    %rsi, %r12        /* x1 */
    movq    %rdx, %r13        /* x2 */
    movq    %rcx, %r14        /* y_1 */
    movq    %r8,  %r15        /* y_2 */
    /* r9 = A (unchanged) */

    leaq    (%rbx,%rbx,3), %r10   /* r10 = n * 4 */
    salq    $1, %r10              /* r10 = n * 8 = stride (bytes per row) */

    /*==============================================================
     * Part 1: x1 += A * y_1   (row-wise dot products)
     *==============================================================*/
    xorq    %r11, %r11            /* i = 0 */
    movq    %r9, %rax             /* current row pointer = A */

.loop_x1_outer:
    /* Initialize vector accumulator to zero */
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Inner loop over j (columns), vectorized by 4 */
    xorq    %rcx, %rcx            /* j = 0 */
    leaq    -4(%rbx), %rdx        /* rdx = n - 4 (limit for vector loop) */

    cmpq    $4, %rbx
    jl      .Lx1_scalar_start     /* if n < 4, skip vector loop */

.loop_x1_vector:
    vmovupd (%r14,%rcx,8), %ymm0          /* load y_1[j..j+3] */
    vmovupd (%rax,%rcx,8), %ymm1          /* load A[i][j..j+3] */
    vmulpd  %ymm1, %ymm0, %ymm2           /* ymm2 = y_1 * A_row */
    vaddpd  %ymm2, %ymm3, %ymm3           /* accumulate */
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jle     .loop_x1_vector

.Lx1_scalar_start:
    /* Horizontal reduction of ymm3 -> scalar in xmm5 */
    vextractf128 $1, %ymm3, %xmm0         /* high 128 bits */
    vaddpd   %xmm0, %xmm3, %xmm3          /* add high to low */
    vhaddpd  %xmm3, %xmm3, %xmm3          /* horizontal add -> xmm3[0] = sum of 4 */
    vmovsd   %xmm3, %xmm5                 /* xmm5 = scalar accumulator */

    /* Scalar cleanup loop for remaining elements */
.loop_x1_scalar:
    cmpq    %rbx, %rcx
    jge     .Lx1_update_x1

    vmovsd  (%r14,%rcx,8), %xmm0          /* y_1[j] */
    vmovsd  (%rax,%rcx,8), %xmm1          /* A[i][j] */
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rcx
    jmp     .loop_x1_scalar

.Lx1_update_x1:
    /* x1[i] += sum */
    vaddsd  (%r12,%r11,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r12,%r11,8)

    /* Next row */
    incq    %r11
    addq    %r10, %rax                    /* advance to next row */
    cmpq    %rbx, %r11
    jl      .loop_x1_outer

    /*==============================================================
     * Part 2: x2 += A^T * y_2   (column-wise via outer product)
     * Reformulated: for each row j, x2 += y_2[j] * (row j of A)
     *==============================================================*/
    xorq    %r11, %r11            /* j = 0 */
    movq    %r9, %rax             /* current row pointer = A */

.loop_x2_outer:
    /* Broadcast y_2[j] to all lanes of ymm4 */
    vbroadcastsd (%r15,%r11,8), %ymm4

    /* Inner loop over i (columns), vectorized by 4 */
    xorq    %rcx, %rcx            /* i = 0 */
    leaq    -4(%rbx), %rdx        /* rdx = n - 4 */

    cmpq    $4, %rbx
    jl      .Lx2_scalar_start

.loop_x2_vector:
    vmovupd (%r13,%rcx,8), %ymm5          /* load x2[i..i+3] */
    vmovupd (%rax,%rcx,8), %ymm6          /* load A[j][i..i+3] */
    vmulpd  %ymm4, %ymm6, %ymm7           /* ymm7 = y_2[j] * A_row */
    vaddpd  %ymm7, %ymm5, %ymm5           /* accumulate into x2 */
    vmovupd %ymm5, (%r13,%rcx,8)          /* store updated x2 */
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jle     .loop_x2_vector

.Lx2_scalar_start:
    /* Scalar cleanup loop for remaining elements.
     * xmm4 still holds y_2[j] in low lane (from vbroadcastsd). */
.loop_x2_scalar:
    cmpq    %rbx, %rcx
    jge     .Lx2_next_row

    vmovsd  (%r13,%rcx,8), %xmm5          /* x2[i] */
    vmovsd  (%rax,%rcx,8), %xmm6          /* A[j][i] */
    vmulsd  %xmm4, %xmm6, %xmm6           /* xmm6 = y_2[j] * A[j][i] */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rcx,8)          /* store back */
    incq    %rcx
    jmp     .loop_x2_scalar

.Lx2_next_row:
    /* Next row of A */
    incq    %r11
    addq    %r10, %rax
    cmpq    %rbx, %r11
    jl      .loop_x2_outer

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
