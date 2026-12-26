.section .text
.globl syrk
.type syrk, @function
.align 16
syrk:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* m */
    movq    %rdx, %r14            /* C base */
    movq    %rcx, %r15            /* A base */

    /* Broadcast beta to YMM register for vector scaling */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta */
    /* alpha remains in xmm0 for final scalar multiplication */

    /* Compute strides in bytes */
    movq    %r12, %rax
    salq    $3, %rax              /* n * 8 */
    movq    %rax, %r10            /* stride_C = n*8 */
    movq    %r13, %rax
    salq    $3, %rax              /* m * 8 */
    movq    %rax, %r11            /* stride_A = m*8 */

    /* Initialize row pointers for i=0 */
    movq    %r14, %r9             /* C_row_i = C */
    movq    %r15, %rdi            /* A_row_i = A */
    xorq    %r8, %r8              /* i = 0 */

.loop_i:
    cmpq    %r12, %r8
    jge     .end_i

    /* limit_j = i + 1 (number of elements to update in row i) */
    leaq    1(%r8), %rdx

    /* ---------- Scale C[i, 0..i] by beta (vectorized) ---------- */
    xorq    %rsi, %rsi            /* j = 0 */
.scale_loop:
    leaq    4(%rsi), %rcx
    cmpq    %rdx, %rcx
    jg      .scale_remainder

    vmovupd (%r9,%rsi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .scale_loop

.scale_remainder:
    cmpq    %rdx, %rsi
    jge     .scale_done
    vmovsd  (%r9,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rsi,8)
    incq    %rsi
    jmp     .scale_remainder

.scale_done:

    /* ---------- Accumulate alpha * A[i,:] * A[j,:]^T for j <= i ---------- */
    movq    %r15, %rsi            /* a_j_ptr = A (row 0) */
    movq    %r9, %rax             /* c_ptr = C_row_i */
    xorq    %rbx, %rbx            /* j = 0 */

.loop_j_block:
    /* Process two j's at a time */
    leaq    2(%rbx), %rcx
    cmpq    %rdx, %rcx
    jg      .j_remainder_block

    /* a_j1_ptr = a_j_ptr + stride_A */
    leaq    (%rsi,%r11), %rbp

    /* Initialize two accumulators */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    xorq    %rcx, %rcx            /* k = 0 */

.loop_k_block:
    cmpq    %r13, %rcx
    jge     .end_k_block

    leaq    4(%rcx), %r10         /* use r10 as temporary for k+4 */
    cmpq    %r13, %r10
    jg      .k_remainder_block

    /* Load A[i, k:k+4] */
    vmovupd (%rdi,%rcx,8), %ymm2

    /* Load A[j, k:k+4] */
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4

    /* Load A[j+1, k:k+4] */
    vmovupd (%rbp,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5

    movq    %r10, %rcx            /* k += 4 */
    jmp     .loop_k_block

.k_remainder_block:
    cmpq    %r13, %rcx
    jge     .end_k_block

    /* Scalar remainder for two j's */
    vmovsd  (%rdi,%rcx,8), %xmm2        /* A[i, k] */

    vmovsd  (%rsi,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4

    vmovsd  (%rbp,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    incq    %rcx
    jmp     .k_remainder_block

.end_k_block:
    /* Reduce accumulator for j */
    vextractf128 $1, %ymm4, %xmm3
    vaddpd  %xmm3, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    /* Reduce accumulator for j+1 */
    vextractf128 $1, %ymm5, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  8(%rax), %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, 8(%rax)

    /* Advance pointers for next two j's */
    addq    $2, %rbx
    addq    %r11, %rsi
    addq    %r11, %rsi
    addq    $16, %rax
    jmp     .loop_j_block

.j_remainder_block:
    cmpq    %rdx, %rbx
    jge     .end_accumulation

    /* Process single remaining j */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rcx, %rcx

.loop_k_single:
    cmpq    %r13, %rcx
    jge     .end_k_single

    leaq    4(%rcx), %r10         /* use r10 as temporary for k+4 */
    cmpq    %r13, %r10
    jg      .k_remainder_single

    vmovupd (%rdi,%rcx,8), %ymm2
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    movq    %r10, %rcx            /* k += 4 */
    jmp     .loop_k_single

.k_remainder_single:
    cmpq    %r13, %rcx
    jge     .end_k_single
    vmovsd  (%rdi,%rcx,8), %xmm2
    vmovsd  (%rsi,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    incq    %rcx
    jmp     .k_remainder_single

.end_k_single:
    vextractf128 $1, %ymm4, %xmm3
    vaddpd  %xmm3, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    incq    %rbx
    addq    %r11, %rsi
    addq    $8, %rax
    jmp     .j_remainder_block

.end_accumulation:

    /* Recompute stride_C (r10 was used as temporary) */
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %r10

    /* Advance to next row i */
    addq    %r10, %r9             /* C_row_i += stride_C */
    addq    %r11, %rdi            /* A_row_i += stride_A */
    incq    %r8
    jmp     .loop_i

.end_i:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
