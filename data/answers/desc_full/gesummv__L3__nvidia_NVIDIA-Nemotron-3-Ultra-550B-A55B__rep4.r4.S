.section .text
.align 16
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

    /* Load arguments */
    movq    %rdi, %r12            /* r12 = n */
    vmovapd %xmm0, %xmm2          /* xmm2 = alpha */
    vmovapd %xmm1, %xmm3          /* xmm3 = beta  */
    movq    %rsi, %r13            /* r13 = A */
    movq    %rdx, %r14            /* r14 = B */
    movq    %rcx, %r15            /* r15 = tmp */
    movq    %r8,  %rbx            /* rbx = x */
    movq    %r9,  %r11            /* r11 = y */

    /* Compute row stride in bytes: n * 8 */
    movq    %r12, %rbp
    shlq    $3, %rbp              /* rbp = row_stride */

    /* Precompute loop constants: chunks = n/4, rem = n%4 */
    movq    %r12, %r9
    shrq    $2, %r9               /* r9 = chunks */
    movq    %r12, %r10
    andq    $3, %r10              /* r10 = rem */

    /* Save tmp start address for second matvec */
    movq    %r15, %r8             /* r8 = tmp_start */

    /* ========== First matvec: tmp = alpha * A * x ========== */
    movq    %r12, %rcx            /* rcx = row counter (n rows) */

.matvec_A_loop:
    /* Initialize vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Set up pointers for inner loop */
    movq    %r13, %rsi            /* rsi = matrix row pointer (A) */
    movq    %rbx, %rdi            /* rdi = x pointer */
    movq    %r9,  %rdx            /* rdx = chunk counter */

    testq   %rdx, %rdx
    jz      .inner_A_done

.inner_A_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rdx
    jnz     .inner_A_loop

.inner_A_done:
    /* Horizontal reduction of ymm0 to xmm0 low 64 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x11, %xmm0, %xmm1  /* swap the two doubles */
    vaddpd  %xmm1, %xmm0, %xmm0    /* xmm0[63:0] = total sum */

    /* Remainder loop (0-3 elements) */
    movq    %r10, %rdx
    testq   %rdx, %rdx
    jz      .rem_done_A
.rem_loop_A:
    movsd   (%rsi), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .rem_loop_A
.rem_done_A:

    /* Scale by alpha */
    mulsd   %xmm2, %xmm0

    /* Store result to tmp */
    movsd   %xmm0, (%r15)

    /* Advance to next row */
    addq    %rbp, %r13           /* next row of A */
    addq    $8, %r15             /* next element of tmp */
    decq    %rcx
    jnz     .matvec_A_loop

    /* ========== Second matvec: y = beta * B * x + tmp ========== */
    /* Reset pointers */
    movq    %r14, %r13           /* r13 = current row of B (starts at B) */
    movq    %r11, %r15           /* r15 = current output in y (starts at y) */
    movq    %r8,  %r14           /* r14 = current tmp pointer (starts at tmp_start) */
    movq    %r12, %rcx           /* rcx = row counter (n rows) */

.matvec_B_loop:
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r13, %rsi           /* rsi = matrix row pointer (B) */
    movq    %rbx, %rdi           /* rdi = x pointer */
    movq    %r9,  %rdx           /* rdx = chunk counter */

    testq   %rdx, %rdx
    jz      .inner_B_done

.inner_B_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rdx
    jnz     .inner_B_loop

.inner_B_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x11, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    movq    %r10, %rdx
    testq   %rdx, %rdx
    jz      .rem_done_B
.rem_loop_B:
    movsd   (%rsi), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .rem_loop_B
.rem_done_B:

    /* Scale by beta */
    mulsd   %xmm3, %xmm0

    /* Add tmp[i] */
    addsd   (%r14), %xmm0

    /* Store to y */
    movsd   %xmm0, (%r15)

    /* Advance pointers */
    addq    %rbp, %r13           /* next row of B */
    addq    $8, %r15             /* next element of y */
    addq    $8, %r14             /* next element of tmp */
    decq    %rcx
    jnz     .matvec_B_loop

    /* ========== Epilogue ========== */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
