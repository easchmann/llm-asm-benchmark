.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load the 7th argument (y) from the stack */
    movq    8(%rsp), %r10          /* y */

    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r15

    /* rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y */
    /* Use r11 as row index i */
    xorq    %r11, %r11             /* i = 0 */

.outer_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx, %r11, 8), %r13  /* r13 = row_start = rowptr[i] */
    movq    8(%rdx, %r11, 8), %r12 /* r12 = row_end   = rowptr[i+1] */

    /* Check for empty row */
    cmpq    %r13, %r12
    je      .row_empty

    /* Initialize accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0    /* ymm0 = vector accumulator (4 doubles) */
    vxorpd  %xmm1, %xmm1, %xmm1    /* xmm1 = scalar accumulator */

    /* Vectorized inner loop: process 4 nonzeros at a time */
.vector_loop:
    /* Check if at least 4 elements remain: r13 + 3 < r12 */
    leaq    3(%r13), %rax
    cmpq    %rax, %r12
    jle     .scalar_loop           /* Not enough for a full vector */

    /* Load 4 column indices (64-bit) from col[r13] */
    vmovdqu (%rcx, %r13, 8), %ymm2

    /* Prepare mask for gather (all ones) */
    vpcmpeqq %ymm3, %ymm3, %ymm3

    /* Gather 4 x values: x[col[k..k+3]] */
    vpgatherdq (%r9, %ymm2, 8), %ymm3

    /* Load 4 matrix values from val[r13] */
    vmovupd (%r8, %r13, 8), %ymm4

    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Advance index by 4 */
    addq    $4, %r13
    jmp     .vector_loop

/* Scalar remainder loop */
.scalar_loop:
    cmpq    %r13, %r12
    jle     .row_done              /* r13 >= r12 -> done */

    /* Load column index */
    movq    (%rcx, %r13, 8), %r15
    /* Load x[col] and val, multiply, accumulate */
    movsd   (%r9, %r15, 8), %xmm2
    mulsd   (%r8, %r13, 8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %r13
    jmp     .scalar_loop

.row_done:
    /* Horizontal sum of vector accumulator (ymm0) */
    vextractf128 $1, %ymm0, %xmm2  /* High 128 bits */
    vaddpd  %xmm2, %xmm0, %xmm0    /* Add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0    /* Horizontal add within low 128 */
    /* Add scalar accumulator */
    addsd   %xmm1, %xmm0
    /* Store result y[i] */
    movsd   %xmm0, (%r10, %r11, 8)
    jmp     .next_row

.row_empty:
    /* Store 0.0 for empty row */
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r10, %r11, 8)

.next_row:
    incq    %r11
    cmpq    %r11, %rdi
    jne     .outer_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r13
    popq    %r12

    /* Clear upper halves of YMM registers to avoid AVX-SSE transition penalty */
    vzeroupper
    ret

.size spmv, .-spmv
