.section .text
.global gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Save arguments in callee-saved / dedicated registers */
    movq    %rdi, %r12          /* R12 = n (original n) */
    movq    %rsi, %r14          /* R14 = current row pointer (starts at A) */
    movq    %rcx, %r11          /* R11 = original tmp pointer */
    movq    %r8,  %r10          /* R10 = base pointer of x (constant) */
    /* R9 = y pointer (caller-saved, used directly in second loop) */
    /* XMM0 = alpha, XMM1 = beta (caller-saved, used directly) */

    /* Broadcast alpha and beta to YMM registers (4 doubles each) */
    vbroadcastsd  %xmm0, %ymm0          /* YMM0 = [alpha, alpha, alpha, alpha] */
    vbroadcastsd  %xmm1, %ymm1          /* YMM1 = [beta, beta, beta, beta] */

    /* ================================================================
     * First outer loop: compute tmp = A * x
     * ================================================================ */
    movq    %r12, %rbx          /* RBX = row counter = n */
.L_outer_A:
    /* Zero vector accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Reset x pointer for this row */
    movq    %r10, %r8           /* R8 = x pointer */

    /* Vector inner loop: process 4 doubles per iteration */
    movq    %r12, %rax
    shrq    $2, %rax            /* RAX = n / 4 */
    testq   %rax, %rax
    jz      .L_scalar_A

.L_vec_A:
    vmovupd (%r14), %ymm3       /* Load 4 doubles from A row */
    vmovupd (%r8),  %ymm4       /* Load 4 doubles from x */
    vmulpd  %ymm4, %ymm3, %ymm3 /* Multiply A * x */
    vaddpd  %ymm3, %ymm2, %ymm2 /* Accumulate */
    addq    $32, %r14           /* Advance A row pointer by 4*8 */
    addq    $32, %r8            /* Advance x pointer by 4*8 */
    decq    %rax
    jnz     .L_vec_A

    /* Horizontal reduction of YMM2 to XMM2 (sum of 4 doubles) */
.L_scalar_A:
    vextractf128 $1, %ymm2, %xmm3   /* High 128 bits -> XMM3 */
    vaddpd  %xmm3, %xmm2, %xmm2     /* Add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2     /* Horizontal add pairs */
    vhaddpd %xmm2, %xmm2, %xmm2     /* Horizontal add again -> sum in low 64 bits */

    /* Scalar remainder loop: process n % 4 elements */
    movq    %r12, %rax
    andq    $3, %rax            /* RAX = n % 4 */
    testq   %rax, %rax
    jz      .L_store_tmp

.L_rem_A:
    vmovsd  (%r14), %xmm3       /* Load scalar from A */
    vmovsd  (%r8),  %xmm4       /* Load scalar from x */
    vmulsd  %xmm4, %xmm3, %xmm3 /* Multiply */
    vaddsd  %xmm3, %xmm2, %xmm2 /* Accumulate */
    addq    $8, %r14            /* Advance A by 8 bytes */
    addq    $8, %r8             /* Advance x by 8 bytes */
    decq    %rax
    jnz     .L_rem_A

    /* Store dot product to tmp */
.L_store_tmp:
    vmovsd  %xmm2, (%r11)       /* Store to tmp (R11 is tmp pointer) */
    addq    $8, %r11            /* Advance tmp pointer */

    /* Next row */
    decq    %rbx
    jnz     .L_outer_A

    /* ================================================================
     * Second outer loop: compute y = alpha*tmp + beta*B*x
     * ================================================================ */
    movq    %r12, %rbx          /* RBX = row counter = n */
    movq    %rdx, %r14          /* R14 = B (row pointer) */
    movq    %rcx, %r11          /* R11 = tmp pointer (reset to start) */
    /* R9 = y pointer (already in R9 from calling convention) */
    /* R10 = x base pointer (unchanged) */

.L_outer_B:
    /* Zero vector accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Reset x pointer for this row */
    movq    %r10, %r8           /* R8 = x pointer */

    /* Vector inner loop for B */
    movq    %r12, %rax
    shrq    $2, %rax            /* RAX = n / 4 */
    testq   %rax, %rax
    jz      .L_scalar_B

.L_vec_B:
    vmovupd (%r14), %ymm3       /* Load 4 doubles from B row */
    vmovupd (%r8),  %ymm4       /* Load 4 doubles from x */
    vmulpd  %ymm4, %ymm3, %ymm3 /* Multiply B * x */
    vaddpd  %ymm3, %ymm2, %ymm2 /* Accumulate */
    addq    $32, %r14           /* Advance B row pointer */
    addq    $32, %r8            /* Advance x pointer */
    decq    %rax
    jnz     .L_vec_B

    /* Horizontal reduction of YMM2 to XMM2 */
.L_scalar_B:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* Scalar remainder loop for B */
    movq    %r12, %rax
    andq    $3, %rax            /* RAX = n % 4 */
    testq   %rax, %rax
    jz      .L_combine

.L_rem_B:
    vmovsd  (%r14), %xmm3       /* Load scalar from B */
    vmovsd  (%r8),  %xmm4       /* Load scalar from x */
    vmulsd  %xmm4, %xmm3, %xmm3 /* Multiply */
    vaddsd  %xmm3, %xmm2, %xmm2 /* Accumulate */
    addq    $8, %r14            /* Advance B */
    addq    $8, %r8             /* Advance x */
    decq    %rax
    jnz     .L_rem_B

    /* Combine: y_i = alpha * tmp_i + beta * (B*x)_i */
    /* XMM2 now holds (B*x)_i (scalar in low 64 bits) */
.L_combine:
    vmovsd  (%r11), %xmm3       /* Load tmp_i */
    vmulsd  %xmm0, %xmm3, %xmm3 /* alpha * tmp_i */
    vmulsd  %xmm1, %xmm2, %xmm2 /* beta * (B*x)_i */
    vaddsd  %xmm3, %xmm2, %xmm2 /* alpha*tmp + beta*Bx */

    /* Store result to y */
    vmovsd  %xmm2, (%r9)        /* Store to y */
    addq    $8, %r11            /* Advance tmp pointer */
    addq    $8, %r9             /* Advance y pointer */

    /* Next row */
    decq    %rbx
    jnz     .L_outer_B

    /* Clean up AVX state */
    vzeroupper

    /* Epilogue: restore callee-saved registers and return */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
