    .text

/*
 * Multiply an M-by-K matrix by a K-by-N matrix.
 *
 * Register inputs:
 *   r8  = M, remaining row count
 *   r9  = N
 *   r10 = K
 *   rdi = output matrix
 *   rsi = left input matrix
 *   rdx = right input matrix
 *
 * The output row is initialized with the k=0 product, then the remaining
 * products are accumulated.  Four columns are processed per AVX vector.
 */
    .macro MATMUL_KERNEL
.Lmm3_row_loop\@:
    vbroadcastsd (%rsi), %ymm0
    movq %rdx, %r11
    xorl %eax, %eax

.Lmm3_first_vector_test\@:
    leaq 4(%rax), %rcx
    cmpq %r9, %rcx
    jg .Lmm3_first_scalar_test\@
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq $4, %rax
    jmp .Lmm3_first_vector_test\@

.Lmm3_first_scalar_test\@:
    cmpq %r9, %rax
    jge .Lmm3_first_done\@
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax,8)
    incq %rax
    jmp .Lmm3_first_scalar_test\@

.Lmm3_first_done\@:
    movq %r10, %r12
    decq %r12
    jz .Lmm3_advance_row\@

    leaq 8(%rsi), %rbx
    leaq (%rdx,%r9,8), %r11

.Lmm3_k_loop\@:
    vbroadcastsd (%rbx), %ymm0
    xorl %eax, %eax

.Lmm3_accum_vector_test\@:
    leaq 4(%rax), %rcx
    cmpq %r9, %rcx
    jg .Lmm3_accum_scalar_test\@
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq $4, %rax
    jmp .Lmm3_accum_vector_test\@

.Lmm3_accum_scalar_test\@:
    cmpq %r9, %rax
    jge .Lmm3_accum_done\@
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax,8)
    incq %rax
    jmp .Lmm3_accum_scalar_test\@

.Lmm3_accum_done\@:
    addq $8, %rbx
    leaq (%r11,%r9,8), %r11
    decq %r12
    jnz .Lmm3_k_loop\@

.Lmm3_advance_row\@:
    leaq (%rdi,%r9,8), %rdi
    leaq (%rsi,%r10,8), %rsi
    decq %r8
    jnz .Lmm3_row_loop\@
    .endm

    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp

    /* Preserve the register arguments that will be needed in later stages. */
    movq %rdi, -48(%rbp)       /* ni */
    movq %rsi, -56(%rbp)       /* nj */
    movq %rdx, -64(%rbp)       /* nk */
    movq %rcx, -72(%rbp)       /* nl */
    movq %r8,  -80(%rbp)       /* nm */
    movq %r9,  -88(%rbp)       /* E */

    /* E = A * B: (ni x nk) * (nk x nj). */
    movq -48(%rbp), %r8
    movq -56(%rbp), %r9
    movq -64(%rbp), %r10
    movq -88(%rbp), %rdi
    movq 16(%rbp), %rsi        /* A */
    movq 24(%rbp), %rdx        /* B */
    MATMUL_KERNEL

    /* F = C * D: (nj x nm) * (nm x nl). */
    movq -56(%rbp), %r8
    movq -72(%rbp), %r9
    movq -80(%rbp), %r10
    movq 32(%rbp), %rdi        /* F */
    movq 40(%rbp), %rsi        /* C */
    movq 48(%rbp), %rdx        /* D */
    MATMUL_KERNEL

    /* G = E * F: (ni x nj) * (nj x nl). */
    movq -48(%rbp), %r8
    movq -72(%rbp), %r9
    movq -56(%rbp), %r10
    movq 56(%rbp), %rdi        /* G */
    movq -88(%rbp), %rsi       /* E */
    movq 32(%rbp), %rdx        /* F */
    MATMUL_KERNEL

    vzeroupper
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
