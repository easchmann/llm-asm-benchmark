/* mvt: performs matrix-vector operations:
   x1[i] += sum_j A[i*n+j] * y1[j]
   x2[i] += sum_j A[j*n+i] * y2[j]
   Using AVX2, only SSE/AVX/AVX2 instructions.
   System V AMD64, AT&T syntax.
*/

    .text
    .globl mvt
    .type mvt, @function
mvt:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12      /* n */
    movq    %rsi, %r13      /* x1 */
    movq    %rdx, %r14      /* x2 */
    movq    %rcx, %r15      /* y1 */
    movq    %r8,  %rbx      /* y2 */
    movq    %r9,  %rbp      /* A */

    xorl    %r10d, %r10d    /* i = 0 */

.L_row_loop:
    cmpq    %r12, %r10      /* i >= n ? */
    jge     .L_done

    /* row_ptr = A + i*n*8 */
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%rbp, %rax, 8), %r11

    /* y2_i = y2[i] (scalar) */
    movsd   (%rbx, %r10, 8), %xmm5

    /* broadcast y2_i to ymm7 */
    vbroadcastsd %xmm5, %ymm7

    /* accumulator for dot product in ymm0 = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* column index j = 0 */
    xorl    %ecx, %ecx

    /* vector count = n / 4 */
    movq    %r12, %rax
    shrq    $2, %rax
    movq    %rax, %r9

    /* if vec_count == 0, go straight to scalar loop */
    testq   %r9, %r9
    jz      .L_scalar_loop

.L_vector_loop:
    /* load A[i][j..j+3] and y1[j..j+3] */
    vmovupd (%r11, %rcx, 8), %ymm1
    vmovupd (%r15, %rcx, 8), %ymm2

    /* acc += A*y1 */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    /* update x2[j] += A*y2_i */
    vmovupd (%r14, %rcx, 8), %ymm4
    vmulpd  %ymm1, %ymm7, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rcx, 8)

    addq    $4, %rcx
    decq    %r9
    jnz     .L_vector_loop

    /* Reduce 4‑lane accumulator to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_scalar_loop:
    /* process remaining columns (j < n) */
    cmpq    %r12, %rcx
    jge     .L_add_x1

    /* scalar dot‑product term */
    movsd   (%r11, %rcx, 8), %xmm1   /* A[i][j] */
    movsd   (%r15, %rcx, 8), %xmm2   /* y1[j] */
    mulsd   %xmm2, %xmm1             /* A*y1 */
    addsd   %xmm1, %xmm0             /* sum += A*y1 */

    /* scalar x2 update */
    movsd   (%r14, %rcx, 8), %xmm3   /* x2[j] */
    movsd   (%r11, %rcx, 8), %xmm2   /* reload A[i][j] */
    mulsd   %xmm5, %xmm2             /* A*y2_i */
    addsd   %xmm2, %xmm3             /* x2[j] + A*y2_i */
    movsd   %xmm3, (%r14, %rcx, 8)   /* store */

    incq    %rcx
    jmp     .L_scalar_loop

.L_add_x1:
    /* add sum to x1[i] */
    movsd   (%r13, %r10, 8), %xmm1   /* x1[i] */
    addsd   %xmm0, %xmm1             /* x1[i] + sum */
    movsd   %xmm1, (%r13, %r10, 8)   /* store */

    incq    %r10
    jmp     .L_row_loop

.L_done:
    vzeroupper                      /* avoid AVX‑SSE transition penalty */

    /* restore callee‑saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
