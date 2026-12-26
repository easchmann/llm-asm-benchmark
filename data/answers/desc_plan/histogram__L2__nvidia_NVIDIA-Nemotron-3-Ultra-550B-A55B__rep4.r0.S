#include <sys/asm.h>

.text
.globl histogram
.type histogram, @function
histogram:
    /* Prologue: save callee-saved registers (6 * 8 = 48 bytes) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* data */
    movq    %rdx, %rbx        /* nbins (temporary) */
    movq    %rcx, %r14        /* hist */

    /* ------------------------------------------------------------
     * Zero the hist array (nbins elements)
     * ----------------------------------------------------------*/
    vxorpd  %ymm0, %ymm0, %ymm0        /* zero vector */

    movq    %rbx, %r8                  /* nbins */
    shrq    $2, %r8                    /* number of 4-element chunks */
    xorq    %r9, %r9                   /* byte offset index (in elements) */

.zero_vec_loop:
    testq   %r8, %r8
    jz      .zero_scalar
    vmovdqu %ymm0, (%r14,%r9,8)        /* store 4 zeros (32 bytes) */
    addq    $4, %r9
    decq    %r8
    jmp     .zero_vec_loop

.zero_scalar:
    movq    %rbx, %r8
    andq    $3, %r8                    /* remainder elements (0-3) */
    testq   %r8, %r8
    jz      .hist_loop
.zero_scalar_loop:
    movq    $0, (%r14,%r9,8)
    addq    $1, %r9
    decq    %r8
    jnz     .zero_scalar_loop

    /* ------------------------------------------------------------
     * Main histogram loop: process 4 elements per iteration
     * ----------------------------------------------------------*/
.hist_loop:
    movq    %r12, %r8                  /* n */
    shrq    $2, %r8                    /* number of full vectors */
    testq   %r8, %r8
    jz      .remainder_loop

.vec_loop:
    vmovdqu (%r13), %ymm1              /* load 4 indices (unaligned) */
    addq    $32, %r13                  /* advance data pointer by 32 bytes */

    /* Extract low 128 bits (already in %xmm1) */
    vpextrq $0, %xmm1, %r9             /* index 0 */
    vpextrq $1, %xmm1, %r10            /* index 1 */

    /* Extract high 128 bits */
    vextracti128 $1, %ymm1, %xmm2
    vpextrq $0, %xmm2, %r11            /* index 2 */
    vpextrq $1, %xmm2, %r15            /* index 3 */

    /* Increment histogram bins */
    addq    $1, (%r14,%r9,8)
    addq    $1, (%r14,%r10,8)
    addq    $1, (%r14,%r11,8)
    addq    $1, (%r14,%r15,8)

    decq    %r8
    jnz     .vec_loop

    /* ------------------------------------------------------------
     * Remainder loop: process last 1-3 elements
     * ----------------------------------------------------------*/
.remainder_loop:
    movq    %r12, %r8
    andq    $3, %r8                    /* n % 4 */
    testq   %r8, %r8
    jz      .done

.rem_loop:
    movq    (%r13), %r9                /* load single index */
    addq    $8, %r13                   /* advance data pointer */
    addq    $1, (%r14,%r9,8)           /* increment bin */
    decq    %r8
    jnz     .rem_loop

.done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
