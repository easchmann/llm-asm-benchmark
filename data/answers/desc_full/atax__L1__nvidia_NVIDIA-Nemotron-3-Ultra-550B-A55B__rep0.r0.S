/* atax.S - AVX2 implementation of atax
 * Computes y = A^T * (A * x) with intermediate storage in tmp.
 * Arguments: m, n, A (m x n row-major), x (n), y (n), tmp (m)
 * Uses System V AMD64 ABI.
 */

.section .text
.globl atax
.type atax, @function
atax:
    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for base pointers */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* x */
    movq    %r8,  %r14        /* y */
    movq    %r9,  %r15        /* tmp */

    /* rdi = m, rsi = n */
    movq    %rsi, %r11        /* n */
    xorq    %r10, %r10        /* i = 0 */

    /* Zero y array */
    movq    %r14, %r8         /* y pointer */
    movq    %r11, %rcx        /* n */
    shrq    $2, %rcx          /* chunk count (4 doubles per chunk) */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rcx
    jnz     .Lzero_vec
    /* Remainder elements */
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_done
.Lzero_rem:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %rcx
    jnz     .Lzero_rem
.Lzero_done:

    /* Precompute row stride in bytes: n * 8 */
    movq    %r11, %rax
    shlq    $3, %rax          /* rax = n * 8 */
    /* row_ptr = A */
    movq    %r12, %rsi

    /* Outer loop over rows i = 0 .. m-1 */
.Louter:
    /* Dot product: tmp_i = sum_j A[i][j] * x[j] */
    movq    %rsi, %rdx        /* A pointer for this row */
    movq    %r13, %r8         /* x pointer */
    movq    %r11, %rcx
    shrq    $2, %rcx          /* vector loop count */
    vxorpd  %ymm1, %ymm1, %ymm1   /* vector accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4   /* scalar accumulator */

    testq   %rcx, %rcx
    jz      .Ldot_rem_start
.Ldot_vec:
    vmovupd (%rdx), %ymm2
    vmovupd (%r8),  %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jnz     .Ldot_vec

.Ldot_rem_start:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Ldot_hsum
.Ldot_rem:
    vmovsd  (%rdx), %xmm2
    vmovsd  (%r8),  %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jnz     .Ldot_rem

.Ldot_hsum:
    /* Horizontal sum of ymm1 into xmm4 */
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4

    /* Store tmp[i] = tmp_i */
    vmovsd  %xmm4, (%r15, %r10, 8)

    /* Broadcast tmp_i for vector update */
    vbroadcastsd %xmm4, %ymm2

    /* Update y: y[j] += A[i][j] * tmp_i */
    movq    %rsi, %rdx        /* A pointer */
    movq    %r14, %r8         /* y pointer */
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lupdate_rem_start
.Lupdate_vec:
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jnz     .Lupdate_vec

.Lupdate_rem_start:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Louter_next
.Lupdate_rem:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  (%r8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jnz     .Lupdate_rem

.Louter_next:
    /* Advance to next row */
    addq    %rax, %rsi        /* row_ptr += n*8 */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

    /* Clean up and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size atax, .-atax
