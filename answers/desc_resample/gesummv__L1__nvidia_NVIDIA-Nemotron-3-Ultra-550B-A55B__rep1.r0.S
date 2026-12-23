#include <linux/unistd.h>

.text
.globl gesummv
.type gesummv, @function

gesummv:
    /* 
     * System V AMD64 calling convention:
     * RDI = n (long)
     * XMM0 = alpha (double)
     * XMM1 = beta (double)
     * RSI = A (const double*)
     * RDX = B (const double*)
     * RCX = tmp (double*)
     * R8  = x (const double*)
     * R9  = y (double*)
     */

    /* Save callee-saved registers we will use */
    pushq   %r12
    pushq   %r13
    pushq   %r15

    /* Move arguments to convenient registers */
    movq    %rdi, %r11        /* r11 = n */
    xorq    %r10, %r10        /* r10 = i = 0 */

    /* Precompute n_vec = n/4 and rem = n%4 */
    movq    %r11, %r12
    shrq    $2, %r12          /* r12 = n_vec */
    movq    %r11, %r13
    andq    $3, %r13          /* r13 = rem */

    /* Alpha in xmm0, beta in xmm1 (keep them there) */

.row_loop:
    cmpq    %r10, %r11
    jge     .done

    /* Zero vector accumulators for A*x and B*x */
    vxorpd  %ymm2, %ymm2, %ymm2   /* sumA */
    vxorpd  %ymm3, %ymm3, %ymm3   /* sumB */

    /* Compute row byte offset = i * n * 8 */
    movq    %r10, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    movq    %rax, %r15            /* r15 = row_offset */

    /* Vector loop counter */
    movq    %r12, %rdi            /* rdi = n_vec */
    xorq    %rax, %rax            /* rax = column byte offset */

.vec_loop:
    testq   %rdi, %rdi
    jz      .vec_done

    /* Load 4 doubles from A, B, x */
    vmovupd (%rsi, %r15, 1), %ymm4    /* A[i][j:j+4] */
    vmovupd (%rdx, %r15, 1), %ymm5    /* B[i][j:j+4] */
    vmovupd (%r8, %rax, 1), %ymm6     /* x[j:j+4] */

    /* Multiply and accumulate */
    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $32, %rax               /* advance column offset by 4*8 */
    decq    %rdi
    jnz     .vec_loop

.vec_done:
    /* Horizontal sum of ymm2 (sumA) -> xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = total sumA */

    /* Horizontal sum of ymm3 (sumB) -> xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     /* xmm3[0] = total sumB */

    /* Process remainder elements (1-3) */
    testq   %r13, %r13
    jz      .rem_done

    /* Use xmm4, xmm5 for remainder accumulation */
    vxorpd  %xmm4, %xmm4, %xmm4     /* rem_sumA */
    vxorpd  %xmm5, %xmm5, %xmm5     /* rem_sumB */
    movq    %r13, %rdi              /* rdi = rem count */

.rem_loop:
    /* Load scalar elements */
    vmovsd  (%rsi, %r15, 1), %xmm6  /* A[i][j] */
    vmovsd  (%rdx, %r15, 1), %xmm7  /* B[i][j] */
    vmovsd  (%r8, %rax, 1), %xmm8   /* x[j] */

    /* Multiply and accumulate */
    vmulsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm5, %xmm5

    addq    $8, %r15                /* advance row offset */
    addq    $8, %rax                /* advance column offset */
    decq    %rdi
    jnz     .rem_loop

.rem_done:
    /* Add remainder to vector sums */
    vaddsd  %xmm4, %xmm2, %xmm2     /* xmm2 = sumA */
    vaddsd  %xmm5, %xmm3, %xmm3     /* xmm3 = sumB */

    /* Store tmp[i] = sumA */
    vmovsd  %xmm2, (%rcx, %r10, 8)

    /* Compute y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm0, %xmm2, %xmm4     /* xmm4 = alpha * sumA */
    vmulsd  %xmm1, %xmm3, %xmm3     /* xmm3 = beta * sumB */
    vaddsd  %xmm3, %xmm4, %xmm4     /* xmm4 = y[i] */

    /* Store y[i] */
    vmovsd  %xmm4, (%r9, %r10, 8)

    /* Next row */
    incq    %r10
    jmp     .row_loop

.done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r13
    popq    %r12
    ret

.size gesummv, .-gesummv
