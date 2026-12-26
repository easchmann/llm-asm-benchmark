/* gemver.S - AVX2 implementation of gemver kernel */

#include <asm/unistd.h>

.section .text
.global gemver
.type gemver, @function
.align 16

gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (w, x, y, z) after pushes */
    movq    48(%rsp), %r10      /* w */
    movq    56(%rsp), %r11      /* x */
    movq    64(%rsp), %rbx      /* y */
    movq    72(%rsp), %r12      /* z */

    /* rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 */
    /* xmm0 = alpha, xmm1 = beta */

    /* Broadcast alpha and beta to YMM for vector ops */
    vbroadcastsd %xmm0, %ymm2   /* ymm2 = alpha */
    vbroadcastsd %xmm1, %ymm3   /* ymm3 = beta */

    /* r15 = n & -4 (multiple of 4) */
    movq    %rdi, %r15
    andq    $-4, %r15

    /* ------------------------------------------------------------
     * Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ---------------------------------------------------------- */
    movq    %rsi, %r13          /* r13 = current row of A */
    xorq    %r14, %r14          /* r14 = row index i */

.L1_row:
    cmpq    %rdi, %r14
    jge     .L1_done

    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx, %r14, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4   /* ymm4 = u1[i] */
    vmovsd  (%r8, %r14, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5   /* ymm5 = u2[i] */

    /* Vectorized column loop */
    xorq    %rax, %rax
    testq   %r15, %r15
    jz      .L1_row_tail

.L1_vec:
    vmovupd (%r13, %rax, 8), %ymm6      /* A[i][j:j+3] */
    vmovupd (%rcx, %rax, 8), %ymm7      /* v1[j:j+3] */
    vmovupd (%r9, %rax, 8), %ymm8       /* v2[j:j+3] */

    vmulpd  %ymm4, %ymm7, %ymm7         /* u1[i]*v1 */
    vmulpd  %ymm5, %ymm8, %ymm8         /* u2[i]*v2 */
    vaddpd  %ymm8, %ymm7, %ymm7         /* u1*v1 + u2*v2 */
    vaddpd  %ymm7, %ymm6, %ymm6         /* A + ... */
    vmovupd %ymm6, (%r13, %rax, 8)      /* store back */

    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L1_vec

.L1_row_tail:
    /* Scalar tail for remaining columns */
    movq    %r15, %rax
    cmpq    %rdi, %rax
    jge     .L1_row_next

.L1_scalar:
    vmovsd  (%r13, %rax, 8), %xmm6
    vmovsd  (%rcx, %rax, 8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vmovsd  (%r9, %rax, 8), %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13, %rax, 8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_scalar

.L1_row_next:
    leaq    (%r13, %rdi, 8), %r13   /* advance row pointer by n*8 */
    incq    %r14
    jmp     .L1_row

.L1_done:

    /* ------------------------------------------------------------
     * Loop 2: x += beta * A^T * y
     * x[i] += beta * sum_j A[j][i] * y[j]
     * Iterate over rows j, update all columns i.
     * ---------------------------------------------------------- */
    movq    %rsi, %r13          /* r13 = current row of A (starts at A) */
    xorq    %r14, %r14          /* r14 = row index j */

.L2_row:
    cmpq    %rdi, %r14
    jge     .L2_done

    /* t = beta * y[j] */
    vmovsd  (%rbx, %r14, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4      /* xmm4 = beta * y[j] */
    vbroadcastsd %xmm4, %ymm4        /* ymm4 = t */

    /* Vectorized column loop */
    xorq    %rax, %rax
    testq   %r15, %r15
    jz      .L2_row_tail

.L2_vec:
    vmovupd (%r11, %rax, 8), %ymm5      /* x[i:i+3] */
    vmovupd (%r13, %rax, 8), %ymm6      /* A[j][i:i+3] */

    vmulpd  %ymm4, %ymm6, %ymm6         /* t * A */
    vaddpd  %ymm6, %ymm5, %ymm5         /* x += ... */
    vmovupd %ymm5, (%r11, %rax, 8)      /* store x */

    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L2_vec

.L2_row_tail:
    movq    %r15, %rax
    cmpq    %rdi, %rax
    jge     .L2_row_next

.L2_scalar:
    vmovsd  (%r11, %rax, 8), %xmm5
    vmovsd  (%r13, %rax, 8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11, %rax, 8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2_scalar

.L2_row_next:
    leaq    (%r13, %rdi, 8), %r13   /* next row */
    incq    %r14
    jmp     .L2_row

.L2_done:

    /* ------------------------------------------------------------
     * Loop 3: x += z
     * ---------------------------------------------------------- */
    xorq    %rax, %rax
    cmpq    %r15, %rax
    jge     .L3_tail

.L3_vec:
    vmovupd (%r11, %rax, 8), %ymm4
    vmovupd (%r12, %rax, 8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11, %rax, 8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L3_vec

.L3_tail:
    cmpq    %rdi, %rax
    jge     .L3_done

.L3_scalar:
    vmovsd  (%r11, %rax, 8), %xmm4
    vmovsd  (%r12, %rax, 8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11, %rax, 8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L3_scalar

.L3_done:

    /* ------------------------------------------------------------
     * Loop 4: w += alpha * A * x
     * w[i] += alpha * sum_j A[i][j] * x[j]
     * ---------------------------------------------------------- */
    movq    %rsi, %r13          /* r13 = current row of A */
    xorq    %r14, %r14          /* r14 = row index i */

.L4_row:
    cmpq    %rdi, %r14
    jge     .L4_done

    /* Vector accumulator for dot product */
    vxorpd  %ymm6, %ymm6, %ymm6   /* ymm6 = 0 */

    /* Vectorized column loop */
    xorq    %rax, %rax
    testq   %r15, %r15
    jz      .L4_row_tail

.L4_vec:
    vmovupd (%r13, %rax, 8), %ymm7      /* A[i][j:j+3] */
    vmovupd (%r11, %rax, 8), %ymm8      /* x[j:j+3] */
    vmulpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L4_vec

.L4_row_tail:
    /* Scalar tail for remaining columns */
    vxorpd  %xmm9, %xmm9, %xmm9   /* scalar accumulator */
    movq    %r15, %rax
    cmpq    %rdi, %rax
    jge     .L4_hsum

.L4_scalar:
    vmovsd  (%r13, %rax, 8), %xmm7
    vmovsd  (%r11, %rax, 8), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm9
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4_scalar

.L4_hsum:
    /* Horizontal sum of ymm6 (4 lanes) */
    vextractf128 $1, %ymm6, %xmm7   /* high 128 bits (elements 2,3) */
    vaddpd  %xmm7, %xmm6, %xmm6     /* xmm6 = [e0+e2, e1+e3] */
    vhaddpd %xmm6, %xmm6, %xmm6     /* xmm6[0] = sum of 4 elements */

    /* Add scalar tail sum */
    vaddsd  %xmm9, %xmm6, %xmm6

    /* Multiply by alpha and add to w[i] */
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  (%r10, %r14, 8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r10, %r14, 8)

    /* Next row */
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .L4_row

.L4_done:

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
