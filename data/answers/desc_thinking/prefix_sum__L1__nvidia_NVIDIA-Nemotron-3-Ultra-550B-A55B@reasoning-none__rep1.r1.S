.section .text
.balign 16
.globl prefix_sum
.type prefix_sum,@function
prefix_sum:
    /* ------------------------------------------------------------
     * System V AMD64 calling convention:
     *   n  -> %rdi
     *   a  -> %rsi
     *   out -> %rdx
     * ------------------------------------------------------------ */

    /* Save callee-saved registers we use */
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rcx        /* rcx = n (loop counter) */
    movq    %rsi, %r8         /* r8  = a   (input pointer) */
    movq    %rdx, %r9         /* r9  = out (output pointer) */

    xorq    %rax, %rax        /* rax = scalar running sum */

    /* Check if we have at least 4 elements for vector loop */
    cmpq    $4, %rcx
    jl      .Lscalar_loop

.Lvec_loop:
    /* Load 4 int64 values from a */
    vmovdqu (%r8), %ymm2

    /* Inclusive prefix sum inside the vector (4 elements):
     * ymm2 = [a0, a1, a2, a3]
     * Step 1: add adjacent pairs -> [a0, a0+a1, a2, a2+a3]
     * Step 2: add pairs of pairs -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
     */
    vpslldq $8, %ymm2, %ymm3       /* shift left by 8 bytes (1 element) */
    vpaddq  %ymm2, %ymm3, %ymm2    /* ymm2 = [a0, a0+a1, a2, a2+a3] */
    vpslldq $16, %ymm2, %ymm3      /* shift left by 16 bytes (2 elements) */
    vpaddq  %ymm2, %ymm3, %ymm2    /* ymm2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* Add running sum from previous iterations (in rax) */
    vmovq   %rax, %xmm0            /* broadcast running sum to xmm0 */
    vpbroadcastq %xmm0, %ymm0      /* ymm0 = [rax, rax, rax, rax] */
    vpaddq  %ymm0, %ymm2, %ymm2    /* add running sum to all elements */

    /* Extract new running sum (last element of ymm2) */
    vextracti128 $1, %ymm2, %xmm1  /* upper 128 bits (elements 2,3) */
    vmovq   %xmm1, %rax            /* get element 2 */
    vextracti128 $1, %ymm2, %xmm1  /* redundant but safe */
    vpsrlq  $64, %xmm1, %xmm1      /* shift to get element 3 (high 64 of upper 128) */
    vmovq   %xmm1, %rax            /* rax = element 3 = new running sum */

    /* Store results */
    vmovdqu %ymm2, (%r9)

    addq    $4, %r8
    addq    $4, %r9
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvec_loop

    /* ------------------------------------------------------------
     * Scalar epilogue for remaining 0-3 elements
     * ------------------------------------------------------------ */
.Lscalar_loop:
    testq   %rcx, %rcx
    je      .Ldone
    movq    (%r8), %rbx
    addq    %rbx, %rax
    movq    %rax, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    /* Restore callee-saved registers and return */
    popq    %r12
    popq    %rbx
    ret

.size prefix_sum, .-prefix_sum
