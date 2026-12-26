#include <linux/unistd.h>

.text
.global gesummv
.type   gesummv, @function
gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to working registers */
    movq    %rdi, %r12        /* R12 = n */
    movq    %rsi, %r13        /* R13 = rowA (current row of A) */
    movq    %rdx, %r14        /* R14 = rowB (current row of B) */
    /* RCX = tmp, R8 = x, R9 = y are already in place */
    /* Compute stride = n * 8 bytes */
    leaq    (%r12,%r12,4), %r15   /* R15 = n*5? Wait, we need n*8. Let's do: */
    /* Actually: stride = n * 8. n is in R12. */
    movq    %r12, %r15
    salq    $3, %r15            /* R15 = n * 8 */

    xorq    %rbx, %rbx          /* RBX = i = 0 */

.outer_loop:
    cmpq    %r12, %rbx
    jge     .outer_done         /* if i >= n, exit */

    /* Save alpha and beta (XMM0, XMM1) to XMM2, XMM3 for later use */
    vmovsd  %xmm0, %xmm2        /* XMM2 = alpha */
    vmovsd  %xmm1, %xmm3        /* XMM3 = beta */

    /* Zero vector accumulators for A·x and B·x */
    vxorpd  %ymm0, %ymm0, %ymm0 /* YMM0 = 0 (sumA) */
    vxorpd  %ymm1, %ymm1, %ymm1 /* YMM1 = 0 (sumB) */

    /* Vectorized inner loop: process 4 doubles per iteration */
    movq    %r12, %rdi          /* RDI = n */
    shrq    $2, %rdi            /* RDI = n / 4 (trip count for vector loop) */
    testq   %rdi, %rdi
    jz      .scalar_loop        /* if n < 4, skip vector loop */

    xorq    %rax, %rax          /* RAX = j = 0 (element index) */

.vector_loop:
    /* Load 4 elements from A[rowA + j] */
    vmovupd (%r13,%rax,8), %ymm2        /* YMM2 = A[i, j:j+3] */
    /* Load 4 elements from x[j] */
    vmovupd (%r8,%rax,8), %ymm3         /* YMM3 = x[j:j+3] */
    /* Multiply and accumulate into YMM0 */
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Load 4 elements from B[rowB + j] */
    vmovupd (%r14,%rax,8), %ymm2        /* YMM2 = B[i, j:j+3] */
    /* Reuse YMM3 (x[j:j+3]) */
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $4, %rax            /* j += 4 */
    decq    %rdi
    jnz     .vector_loop

.scalar_loop:
    /* Remainder loop for j = (n/4)*4 .. n-1 */
    cmpq    %r12, %rax
    jge     .reduce             /* if j >= n, done */

.scalar_iter:
    /* A part */
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r8,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     /* accumulate into low 64 bits of YMM0 */

    /* B part */
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  (%r8,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1     /* accumulate into low 64 bits of YMM1 */

    incq    %rax
    cmpq    %r12, %rax
    jl      .scalar_iter

.reduce:
    /* Horizontal reduction of YMM0 (sumA) to scalar in XMM0 */
    vextractf128 $1, %ymm0, %xmm2   /* high 128 bits -> XMM2 */
    vaddpd  %xmm2, %xmm0, %xmm0     /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add: XMM0[0] += XMM0[1] */
    /* Now XMM0[0] holds sumA */

    /* Horizontal reduction of YMM1 (sumB) to scalar in XMM1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* Now XMM1[0] holds sumB */

    /* Store tmp[i] = sumA */
    vmovsd  %xmm0, (%rcx,%rbx,8)

    /* Compute y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm2, %xmm0, %xmm0     /* XMM0 = alpha * sumA (XMM2 still holds alpha) */
    vmulsd  %xmm3, %xmm1, %xmm1     /* XMM1 = beta * sumB (XMM3 holds beta) */
    vaddsd  %xmm1, %xmm0, %xmm0     /* XMM0 = alpha*sumA + beta*sumB */

    /* Store y[i] */
    vmovsd  %xmm0, (%r9,%rbx,8)

    /* Advance row pointers to next row */
    addq    %r15, %r13        /* rowA += stride */
    addq    %r15, %r14        /* rowB += stride */

    incq    %rbx              /* i++ */
    jmp     .outer_loop

.outer_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size   gesummv, .-gesummv
