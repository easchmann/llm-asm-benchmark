    .text
    .globl mm3
    .type mm3, @function

/*
 * In-place row-by-row matrix multiplication core.
 *
 * Inputs:
 *   r15 = left matrix, advanced sequentially through its rows
 *   rbx = right matrix base
 *   rdi = output matrix base
 *   r12 = number of output rows
 *   r13 = inner dimension
 *   r14 = number of output columns
 *
 * For each left-matrix row, the output row is cleared and then computed
 * with an i-k-j loop.  Four output columns are processed per AVX vector.
 */
    .macro MM3_MATMUL
.Lmm3_outer_\@:
    movq %r14, %rcx
    movq %rdi, %rsi
    vxorpd %ymm3, %ymm3, %ymm3

.Lmm3_zero_vector_\@:
    cmpq $4, %rcx
    jb .Lmm3_zero_tail_\@
    vmovupd %ymm3, (%rsi)
    addq $32, %rsi
    subq $4, %rcx
    jmp .Lmm3_zero_vector_\@

.Lmm3_zero_tail_\@:
    testq %rcx, %rcx
    je .Lmm3_zero_done_\@
.Lmm3_zero_tail_loop_\@:
    vmovsd %xmm3, (%rsi)
    addq $8, %rsi
    decq %rcx
    jne .Lmm3_zero_tail_loop_\@

.Lmm3_zero_done_\@:
    movq %r13, %r11              /* inner-dimension counter */
    movq %rbx, %r9               /* current right-matrix row */

.Lmm3_k_loop_\@:
    vbroadcastsd (%r15), %ymm0   /* one left-matrix element */
    movq %r14, %rcx
    movq %rdi, %rsi              /* current output element */
    movq %r9, %r10               /* current right-matrix element */

.Lmm3_j_vector_\@:
    cmpq $4, %rcx
    jb .Lmm3_j_tail_\@
    vmovupd (%rsi), %ymm1
    vmulpd (%r10), %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    addq $32, %r10
    subq $4, %rcx
    jmp .Lmm3_j_vector_\@

.Lmm3_j_tail_\@:
    testq %rcx, %rcx
    je .Lmm3_next_k_\@
.Lmm3_j_tail_loop_\@:
    vmovsd (%r10), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rsi), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    addq $8, %r10
    decq %rcx
    jne .Lmm3_j_tail_loop_\@

.Lmm3_next_k_\@:
    addq $8, %r15
    leaq (%r9,%r14,8), %r9
    decq %r11
    jne .Lmm3_k_loop_\@

    leaq (%rdi,%r14,8), %rdi
    decq %r12
    jne .Lmm3_outer_\@
    .endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    /* Save the register arguments.  Stack arguments remain relative to rbp. */
    movq %rdi, -48(%rbp)          /* ni */
    movq %rsi, -56(%rbp)          /* nj */
    movq %rdx, -64(%rbp)          /* nk */
    movq %rcx, -72(%rbp)          /* nl */
    movq %r8,  -80(%rbp)          /* nm */
    movq %r9,  -88(%rbp)          /* E */

    /* E = A * B: (ni x nk) * (nk x nj). */
    movq 16(%rbp), %r15           /* A */
    movq 24(%rbp), %rbx           /* B */
    movq -88(%rbp), %rdi          /* E */
    movq -48(%rbp), %r12          /* ni */
    movq -64(%rbp), %r13          /* nk */
    movq -56(%rbp), %r14          /* nj */
    MM3_MATMUL

    /* F = C * D: (nj x nm) * (nm x nl). */
    movq 40(%rbp), %r15           /* C */
    movq 48(%rbp), %rbx           /* D */
    movq 32(%rbp), %rdi           /* F */
    movq -56(%rbp), %r12          /* nj */
    movq -80(%rbp), %r13          /* nm */
    movq -72(%rbp), %r14          /* nl */
    MM3_MATMUL

    /* G = E * F: (ni x nj) * (nj x nl). */
    movq -88(%rbp), %r15          /* E */
    movq 32(%rbp), %rbx           /* F */
    movq 56(%rbp), %rdi           /* G */
    movq -48(%rbp), %r12          /* ni */
    movq -56(%rbp), %r13          /* nj */
    movq -72(%rbp), %r14          /* nl */
    MM3_MATMUL

    vzeroupper
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
