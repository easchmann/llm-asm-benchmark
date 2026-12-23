/*
 * mm3: G = (A * B) * (C * D)
 *
 * E = A * B       (ni x nj)
 * F = C * D       (nj x nl)
 * G = E * F       (ni x nl)
 *
 * All arithmetic is performed in double precision.  The innermost loops
 * process four adjacent output columns with AVX, followed by a scalar tail.
 */

.text

/*
 * Inline matrix multiplication macro.
 *
 * Input registers/locals:
 *   r15        number of output rows
 *   rbx        number of output columns
 *   -48(%rbp)  inner dimension (at least 1)
 *   r12        output matrix
 *   r13        left input matrix
 *   r14        right input matrix
 *
 * The output matrix is overwritten.  For each output row, the first inner
 * product initializes the row, avoiding a separate zeroing pass.  Subsequent
 * inner products accumulate into it.
 */
.macro MM3_MATMUL
    movq    %r15, %r8                  /* rows remaining */
    movq    %r13, %r9                  /* current left-row element */
    movq    %r12, %r10                 /* current output row */
    leaq    (,%rbx,8), %rsi            /* output/right row size in bytes */

.Lmm3_row\@:
    movq    -48(%rbp), %rdi            /* inner elements remaining */
    movq    %r14, %r11                 /* first right-matrix row */

    /* Initialize output row with left[row,0] * right[0,:]. */
    vbroadcastsd (%r9), %ymm0
    movq    %r10, %rdx                 /* output cursor */
    movq    %r11, %rax                 /* right-matrix cursor */
    movq    %rbx, %rcx                 /* columns remaining */

.Lmm3_first_vector_test\@:
    cmpq    $4, %rcx
    jb      .Lmm3_first_scalar_test\@

    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lmm3_first_vector_test\@

.Lmm3_first_scalar_test\@:
    testq   %rcx, %rcx
    jz      .Lmm3_first_done\@

.Lmm3_first_scalar_loop\@:
    vmulsd  (%rax), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lmm3_first_scalar_loop\@

.Lmm3_first_done\@:
    addq    $8, %r9                    /* next element of left row */
    addq    %rsi, %r11                 /* next right-matrix row */
    decq    %rdi
    jz      .Lmm3_row_done\@

    /* Accumulate the remaining inner products. */
.Lmm3_inner_loop\@:
    vbroadcastsd (%r9), %ymm0
    movq    %r10, %rdx
    movq    %r11, %rax
    movq    %rbx, %rcx

.Lmm3_acc_vector_test\@:
    cmpq    $4, %rcx
    jb      .Lmm3_acc_scalar_test\@

    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lmm3_acc_vector_test\@

.Lmm3_acc_scalar_test\@:
    testq   %rcx, %rcx
    jz      .Lmm3_acc_columns_done\@

.Lmm3_acc_scalar_loop\@:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rax), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lmm3_acc_scalar_loop\@

.Lmm3_acc_columns_done\@:
    addq    $8, %r9
    addq    %rsi, %r11
    decq    %rdi
    jnz     .Lmm3_inner_loop\@

.Lmm3_row_done\@:
    addq    %rsi, %r10                 /* next output row */
    decq    %r8
    jnz     .Lmm3_row\@
.endm


.p2align 4
.globl mm3
.type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /*
     * Stack arguments, relative to rbp:
     *   16 = A, 24 = B, 32 = F, 40 = C, 48 = D, 56 = G
     *
     * Preserve register arguments that will be clobbered by the loops.
     */
    movq    %rdi, -56(%rbp)             /* ni */
    movq    %rsi, -64(%rbp)             /* nj */
    movq    %rdx, -72(%rbp)             /* nk */
    movq    %rcx, -80(%rbp)             /* nl */
    movq    %r8,  -88(%rbp)             /* nm */
    movq    %r9,  -96(%rbp)             /* E */

    /* E (ni x nj) = A (ni x nk) * B (nk x nj). */
    movq    -56(%rbp), %r15
    movq    -64(%rbp), %rbx
    movq    -72(%rbp), %rax
    movq    %rax, -48(%rbp)
    movq    -96(%rbp), %r12
    movq    16(%rbp), %r13
    movq    24(%rbp), %r14
    MM3_MATMUL

    /* F (nj x nl) = C (nj x nm) * D (nm x nl). */
    movq    -64(%rbp), %r15
    movq    -80(%rbp), %rbx
    movq    -88(%rbp), %rax
    movq    %rax, -48(%rbp)
    movq    32(%rbp), %r12
    movq    40(%rbp), %r13
    movq    48(%rbp), %r14
    MM3_MATMUL

    /* G (ni x nl) = E (ni x nj) * F (nj x nl). */
    movq    -56(%rbp), %r15
    movq    -80(%rbp), %rbx
    movq    -64(%rbp), %rax
    movq    %rax, -48(%rbp)
    movq    56(%rbp), %r12
    movq    -96(%rbp), %r13
    movq    32(%rbp), %r14
    MM3_MATMUL

    vzeroupper

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3

.section .note.GNU-stack,"",@progbits
