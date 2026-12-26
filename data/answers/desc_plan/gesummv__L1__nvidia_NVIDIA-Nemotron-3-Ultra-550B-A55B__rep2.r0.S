/* gesummv.S - AVX2 implementation of gesummv */
#include <asm/unistd.h>

.text
.global gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* RBX = n (preserve across calls) */
    movq    %rdi, %rbx

    /* Compute stride = n * 8 bytes */
    leaq    (%rbx,%rbx,4), %r10      /* %r10 = n*5 */
    shlq    $3, %r10                  /* %r10 = n*40? Wait: n*5*8 = n*40. That's wrong. */
    /* Let's recompute: stride = n * 8. */
    /* Better: leaq (%rbx,%rbx,4), %r10 -> 5n, then shlq $3 -> 40n. Not correct. */
    /* Use imul or shift: */
    movq    %rbx, %r10
    shlq    $3, %r10                  /* %r10 = n * 8 */

    /* Compute vec_count = n / 4, rem = n % 4 */
    movq    %rbx, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx
    movq    %rax, %r12                /* vec_count */
    movq    %rdx, %r13                /* rem */

    /* Save alpha, beta in XMM2, XMM3 (scalar) */
    vmovsd  %xmm0, %xmm2              /* alpha */
    vmovsd  %xmm1, %xmm3              /* beta */

    /* Outer loop counter = n */
    movq    %rbx, %rdi

    /* Base pointers already in registers per calling convention:
       RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y
       They will be updated per row. */

.align 16
outer_loop:
    /* Initialize column offset and accumulators */
    xorq    %rax, %rax                /* column byte offset = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4       /* zero vector accumulator for A */
    vxorpd  %ymm5, %ymm5, %ymm5       /* zero vector accumulator for B */
    movq    %r12, %r11                /* vector loop counter */

    /* Vectorized inner loop (4 doubles per iteration) */
    testq   %r11, %r11
    jz      vector_done
.align 16
vector_loop:
    vmovupd (%rsi,%rax), %ymm0        /* load 4 doubles from A */
    vmovupd (%rdx,%rax), %ymm1        /* load 4 doubles from B */
    vmovupd (%r8,%rax),  %ymm6        /* load 4 doubles from x */
    vmulpd  %ymm6, %ymm0, %ymm0       /* A * x */
    vmulpd  %ymm6, %ymm1, %ymm1       /* B * x */
    vaddpd  %ymm0, %ymm4, %ymm4       /* accumulate A dot product */
    vaddpd  %ymm1, %ymm5, %ymm5       /* accumulate B dot product */
    addq    $32, %rax                 /* advance offset by 4*8 bytes */
    decq    %r11
    jnz     vector_loop

vector_done:
    /* Horizontal reduction of YMM4 -> XMM4 (sum in low 64 bits) */
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    /* Horizontal reduction of YMM5 -> XMM5 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    /* Scalar cleanup loop for remaining columns */
    movq    %r13, %r11                /* scalar loop counter */
    testq   %r11, %r11
    jz      scalar_done
.align 16
scalar_loop:
    vmovsd  (%rsi,%rax), %xmm0        /* load A[i][j] */
    vmovsd  (%rdx,%rax), %xmm1        /* load B[i][j] */
    vmovsd  (%r8,%rax),  %xmm6        /* load x[j] */
    vmulsd  %xmm6, %xmm0, %xmm0       /* A * x */
    vmulsd  %xmm6, %xmm1, %xmm1       /* B * x */
    vaddsd  %xmm0, %xmm4, %xmm4       /* accumulate A */
    vaddsd  %xmm1, %xmm5, %xmm5       /* accumulate B */
    addq    $8, %rax
    decq    %r11
    jnz     scalar_loop

scalar_done:
    /* Store tmp[i] = sumA */
    vmovsd  %xmm4, (%rcx)

    /* Compute y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm2, %xmm4, %xmm0       /* alpha * sumA */
    vmulsd  %xmm3, %xmm5, %xmm1       /* beta * sumB */
    vaddsd  %xmm1, %xmm0, %xmm0       /* y[i] */
    vmovsd  %xmm0, (%r9)              /* store y[i] */

    /* Advance row pointers */
    addq    %r10, %rsi                /* next row of A */
    addq    %r10, %rdx                /* next row of B */
    addq    $8, %rcx                  /* next tmp element */
    addq    $8, %r9                   /* next y element */

    /* Decrement outer loop counter */
    decq    %rdi
    jnz     outer_loop

    /* Epilogue */
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
