.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers */
    movq    %rdi, %rbx        /* n */
    movq    %rcx, %r12        /* A */
    movq    %r8,  %r13        /* B */
    movq    %r9,  %r14        /* tmp */
    /* x and y are on stack: 7th at 8(%rsp) before pushes, 8th at 16(%rsp) */
    /* After 6 pushes, stack offset increased by 48 */
    movq    56(%rsp), %rbp    /* x */
    movq    64(%rsp), %r15    /* y */

    /* alpha in %xmm0, beta in %xmm1 (already in correct registers) */

    /* Compute row stride in bytes: n * 8 */
    movq    %rbx, %r11
    shlq    $3, %r11          /* %r11 = n * 8 */

    /* Initialize row pointers */
    movq    %r12, %rdi        /* A_row = A */
    movq    %r13, %rsi        /* B_row = B */
    xorq    %rax, %rax        /* row index i = 0 */

.outer_loop:
    /* Initialize accumulators for this row */
    vxorpd  %ymm2, %ymm2, %ymm2   /* accA = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* accB = 0 */

    /* Set up pointers for inner loop */
    movq    %rbp, %r8         /* x_ptr = x */
    movq    %rdi, %r9         /* A_ptr = A_row */
    movq    %rsi, %r10        /* B_ptr = B_row */
    movq    %rbx, %rcx        /* column counter = n */

.vector_loop:
    cmpq    $4, %rcx
    jl      .scalar_prep

    /* Load 4 doubles from x, A, B */
    vmovupd (%r8), %ymm4      /* x vector */
    vmovupd (%r9), %ymm5      /* A vector */
    vmovupd (%r10), %ymm6     /* B vector */

    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm5, %ymm5   /* A * x */
    vmulpd  %ymm4, %ymm6, %ymm6   /* B * x */
    vaddpd  %ymm5, %ymm2, %ymm2   /* accA += A*x */
    vaddpd  %ymm6, %ymm3, %ymm3   /* accB += B*x */

    /* Advance pointers */
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %rcx
    jmp     .vector_loop

.scalar_prep:
    /* Horizontal reduction of YMM2 (accA) to XMM2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   /* sumA in low 64 bits of xmm2 */

    /* Horizontal reduction of YMM3 (accB) to XMM3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   /* sumB in low 64 bits of xmm3 */

    /* Handle remainder elements (0-3) */
    testq   %rcx, %rcx
    jz      .remainder_done

.scalar_loop:
    /* Load scalar A, x, B */
    movsd   (%r9), %xmm4          /* A */
    movsd   (%r8), %xmm5          /* x */
    mulsd   %xmm5, %xmm4          /* A * x */
    addsd   %xmm4, %xmm2          /* accA += A*x */

    movsd   (%r10), %xmm4         /* B */
    mulsd   %xmm5, %xmm4          /* B * x */
    addsd   %xmm4, %xmm3          /* accB += B*x */

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    decq    %rcx
    jnz     .scalar_loop

.remainder_done:
    /* Store tmp[i] = sumA */
    movsd   %xmm2, (%r14,%rax,8)

    /* Compute y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm0, %xmm2, %xmm4   /* alpha * sumA */
    vmulsd  %xmm1, %xmm3, %xmm5   /* beta * sumB */
    vaddsd  %xmm5, %xmm4, %xmm4   /* y[i] */
    movsd   %xmm4, (%r15,%rax,8)

    /* Advance to next row */
    addq    %r11, %rdi            /* A_row += stride */
    addq    %r11, %rsi            /* B_row += stride */
    incq    %rax
    cmpq    %rbx, %rax
    jne     .outer_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
