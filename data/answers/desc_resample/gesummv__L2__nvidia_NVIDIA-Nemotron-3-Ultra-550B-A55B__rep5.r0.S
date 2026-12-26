.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r10          /* r10 = n */
    movq    %rsi, %r13          /* r13 = A */
    movq    %rdx, %r14          /* r14 = B */
    movq    %rcx, %r15          /* r15 = tmp */
    movq    %r8,  %r12          /* r12 = x */
    /* r9 = y (keep in r9) */

    /* Compute row_stride = n * 8 and vector_limit = n & -4 */
    movq    %rdi, %r11
    shlq    $3, %r11            /* r11 = row_stride */
    movq    %rdi, %rdx
    andq    $-4, %rdx           /* rdx = vector_limit */

    /* Broadcast alpha and beta to YMM registers for vector ops */
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = beta */

    /* ================================================================
     * First loop: tmp = A * x
     * ================================================================ */
    xorq    %rbx, %rbx          /* i = 0 */
    movq    %r13, %rsi          /* rsi = row_ptr_A = A */

.L_loop_tmp:
    cmpq    %r10, %rbx
    jge     .L_end_loop_tmp

    vxorpd  %ymm4, %ymm4, %ymm4 /* accumulator = 0 */
    xorq    %rax, %rax          /* j = 0 */

.L_vec_tmp:
    cmpq    %rdx, %rax
    jge     .L_scalar_tmp

    vmovupd (%rsi,%rax,8), %ymm5    /* load 4 doubles from A row */
    vmovupd (%r12,%rax,8), %ymm2    /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm5, %ymm5     /* multiply */
    vaddpd  %ymm5, %ymm4, %ymm4     /* accumulate */
    addq    $4, %rax
    jmp     .L_vec_tmp

.L_scalar_tmp:
    /* Horizontal sum of ymm4 -> xmm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[0] = sum of 4 elements */

    cmpq    %r10, %rax
    jge     .L_store_tmp

.L_scalar_loop_tmp:
    vmovsd  (%rsi,%rax,8), %xmm2    /* load A[i,j] */
    vmovsd  (%r12,%rax,8), %xmm3    /* load x[j] */
    vmulsd  %xmm3, %xmm2, %xmm2     /* multiply */
    vaddsd  %xmm2, %xmm4, %xmm4     /* accumulate */
    incq    %rax
    cmpq    %r10, %rax
    jne     .L_scalar_loop_tmp

.L_store_tmp:
    vmovsd  %xmm4, (%r15,%rbx,8)    /* tmp[i] = sum */

    incq    %rbx
    addq    %r11, %rsi              /* advance to next row of A */
    jmp     .L_loop_tmp

.L_end_loop_tmp:

    /* ================================================================
     * Second loop: y = alpha * tmp + beta * B * x
     * ================================================================ */
    xorq    %rbx, %rbx          /* i = 0 */
    movq    %r14, %rsi          /* rsi = row_ptr_B = B */

.L_loop_y:
    cmpq    %r10, %rbx
    jge     .L_end_loop_y

    /* alpha * tmp[i] */
    vmovsd  (%r15,%rbx,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4     /* xmm4 = alpha * tmp[i] */

    /* Compute dot product of B row i with x */
    vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator = 0 */
    xorq    %rax, %rax              /* j = 0 */

.L_vec_y:
    cmpq    %rdx, %rax
    jge     .L_scalar_y

    vmovupd (%rsi,%rax,8), %ymm5    /* load 4 doubles from B row */
    vmovupd (%r12,%rax,8), %ymm2    /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm5, %ymm5     /* multiply */
    vaddpd  %ymm5, %ymm4, %ymm4     /* accumulate */
    addq    $4, %rax
    jmp     .L_vec_y

.L_scalar_y:
    /* Horizontal sum of ymm4 -> xmm5 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5     /* xmm5[0] = sum of vector part */

    cmpq    %r10, %rax
    jge     .L_done_inner_y

.L_scalar_loop_y:
    vmovsd  (%rsi,%rax,8), %xmm2    /* load B[i,j] */
    vmovsd  (%r12,%rax,8), %xmm3    /* load x[j] */
    vmulsd  %xmm3, %xmm2, %xmm2     /* multiply */
    vaddsd  %xmm2, %xmm5, %xmm5     /* accumulate */
    incq    %rax
    cmpq    %r10, %rax
    jne     .L_scalar_loop_y

.L_done_inner_y:
    vmulsd  %xmm1, %xmm5, %xmm5     /* beta * dot */
    vaddsd  %xmm5, %xmm4, %xmm4     /* alpha*tmp + beta*dot */
    vmovsd  %xmm4, (%r9,%rbx,8)     /* y[i] */

    incq    %rbx
    addq    %r11, %rsi              /* advance to next row of B */
    jmp     .L_loop_y

.L_end_loop_y:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
